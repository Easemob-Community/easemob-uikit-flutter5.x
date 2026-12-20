/// emkit_translate - 环信 UIKit 5.x Flutter 消息翻译独立插件（plugin.translate）
library;

import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;

/// 宿主自定义翻译提供者回调。
/// 参数 [text] 为原文，[targetLanguage] 为目标语言代码（如 `zh-Hans`、`en`）。
typedef EmTranslateProvider = Future<String> Function(
  String text,
  String targetLanguage,
);

/// 消息翻译独立插件（id: `plugin.translate`）。
/// 支持 [translateProvider] 完全自定义接管，或默认走环信 SDK 翻译（未开通时优雅提示，并可选 [fallbackProvider] 演示回退）。
class EmTranslatePlugin extends EmKitPlugin {
  /// 默认目标语言代码
  final String targetLanguage;

  /// 宿主自定义翻译提供者（配置后优先走该提供者，跳过环信 SDK 翻译）
  final EmTranslateProvider? translateProvider;

  /// SDK 翻译失败/未开通时的可选回退翻译器（例如 Demo 示例演示）
  final EmTranslateProvider? fallbackProvider;

  /// 目标 EmKit 单例（默认全局单例）
  final EmKit _kit;

  EmTranslatePlugin({
    this.targetLanguage = 'zh-Hans',
    this.translateProvider,
    this.fallbackProvider,
    EmKit? kit,
  }) : _kit = kit ?? EmKit.instance;

  @override
  String get id => 'plugin.translate';

  @override
  String get version => '0.3.0';

  @override
  void install(EmPluginApi api) {
    api.declareRequiredOp(Ops.messageTranslate.name);

    // 1. 拦截 Ops.messageTranslate：支持 translateProvider 接管与 SDK 未开通时优雅回退
    api.interceptOp(Ops.messageTranslate, (
      MessageTranslateInput input,
      Future<MessageTranslateOutput> Function(MessageTranslateInput) next,
    ) async {
      final lang = input.targetLanguages.isNotEmpty
          ? input.targetLanguages.first
          : targetLanguage;
      final sourceMsg = _kit.dataLayer.findMessage(input.messageId);
      final sourceText = sourceMsg?.text ?? '';

      // 优先使用宿主自定义的 translateProvider
      if (translateProvider != null) {
        final translated = await translateProvider!(sourceText, lang);
        final res = TranslationResult(
          messageId: input.messageId,
          languageCode: lang,
          translatedText: translated,
        );
        _kit.dataLayer.setTranslation(res);
        return MessageTranslateOutput(result: res);
      }

      // 默认走环信 SDK 翻译服务
      try {
        return await next(input);
      } catch (_) {
        // SDK 未开通翻译或调用异常时，若配置了 fallbackProvider 则回退，否则优雅提示
        if (fallbackProvider != null) {
          final fallbackText = await fallbackProvider!(sourceText, lang);
          final res = TranslationResult(
            messageId: input.messageId,
            languageCode: lang,
            translatedText: fallbackText,
          );
          _kit.dataLayer.setTranslation(res);
          return MessageTranslateOutput(result: res);
        }
        _kit.emitFeedback('info', '翻译服务暂未开通，请在环信控制台开启或配置 translateProvider');
        rethrow;
      }
    });

    // 2. 接管长按菜单「翻译 / 收起译文」动作
    api.registerActionsFilter<Message>(
      ActionListIds.messageLongPress,
      (context, message, defaults) {
        final isText =
            message.type == MessageType.text && (message.text?.isNotEmpty ?? false);
        final existing = message.translation ??
            _kit.dataLayer.getTranslation(message.messageId);
        final next = List<EmAction>.from(defaults);
        final translateAction = EmAction(
          id: MessageLongPressActions.translate,
          label: existing != null ? '收起译文' : '翻译',
          icon: Icons.translate,
          visible: isText,
          perform: () async {
            if (existing != null) {
              _kit.dataLayer.clearTranslation(message.messageId);
              return;
            }
            try {
              await _kit.run(
                Ops.messageTranslate,
                MessageTranslateInput(
                  messageId: message.messageId,
                  targetLanguages: <String>[targetLanguage],
                ),
              );
            } catch (_) {
              // 提示事件已在 interceptOp 中统一派发，此处不重复弹窗
            }
          },
        );
        final idx =
            next.indexWhere((a) => a.id == MessageLongPressActions.translate);
        if (idx >= 0) {
          next[idx] = translateAction;
        } else if (isText) {
          next.add(translateAction);
        }
        return next;
      },
    );

    // 3. 注册气泡下方插槽：渲染译文卡片（含收起按钮）
    api.registerSlot<Message>(
      SlotIds.messageBubbleBottom,
      (context, message, _) {
        final result = message.translation ??
            _kit.dataLayer.getTranslation(message.messageId);
        if (result == null || result.translatedText.isEmpty) return null;
        final isSelf = message.direction == MessageDirection.send;
        return Padding(
          padding: EdgeInsets.only(
            top: 4,
            left: isSelf ? 0 : 44,
            right: isSelf ? 44 : 0,
          ),
          child: Align(
            alignment: isSelf ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              key: Key('em_translation_card_${message.messageId}'),
              constraints: const BoxConstraints(maxWidth: 260),
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
              decoration: BoxDecoration(
                color: EmColors.soft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: EmColors.line, width: 0.8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    result.translatedText,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: EmColors.ink,
                      height: 1.38,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.translate,
                        size: 12,
                        color: EmColors.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '译文 (${result.languageCode})',
                        style: const TextStyle(
                          fontSize: 11,
                          color: EmColors.muted,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        key: Key('em_translation_collapse_${message.messageId}'),
                        onTap: () =>
                            _kit.dataLayer.clearTranslation(message.messageId),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Text(
                            '收起',
                            style: TextStyle(
                              fontSize: 11,
                              color: EmColors.brand,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
