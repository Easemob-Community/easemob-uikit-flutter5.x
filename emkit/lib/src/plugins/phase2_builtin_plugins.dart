import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_action.dart';
import '../core/em_data_layer.dart';
import '../core/em_kit.dart';
import '../core/em_plugin.dart';
import '../generated/catalog.dart';
import '../nav_adapter.dart';
import '../ui/em_phase2_pages.dart';
import '../ui/em_theme.dart';

/// 从 Kit 的 NavAdapter 或给定 BuildContext 中安全获取可用的页面 Context。
BuildContext? _resolveUiContext(EmKit kit, [BuildContext? fallback]) {
  final adapter = kit.navAdapter;
  if (adapter is FlutterNavAdapter &&
      adapter.navigatorKey.currentContext != null) {
    return adapter.navigatorKey.currentContext;
  }
  return fallback;
}

/// 推入新页面（优先使用 NavigatorKey，缺失时回退传入 context）。
Future<T?> _pushPage<T>(
  EmKit kit,
  Widget page, {
  BuildContext? fallbackContext,
}) async {
  final adapter = kit.navAdapter;
  if (adapter is FlutterNavAdapter && adapter.navigatorKey.currentState != null) {
    return adapter.navigatorKey.currentState!.push<T>(
      MaterialPageRoute<T>(builder: (_) => page),
    );
  }
  if (fallbackContext != null && fallbackContext.mounted) {
    return Navigator.of(fallbackContext).push<T>(
      MaterialPageRoute<T>(builder: (_) => page),
    );
  }
  return null;
}

/// 1. 内置引用回复插件（builtin.quote）：
/// - 长按菜单提供「引用」动作；
/// - 输入框上方（composer.top）展示待引用预览条；
/// - 发送前中间件（beforeSend）自动写入 ext['msgQuote'] 与 quote 字段；
/// - 气泡上方（message.bubbleTop）展示引用块，点击跳转高亮原消息。
class BuiltinQuotePlugin extends EmKitPlugin {
  final EmKit _kit;

  BuiltinQuotePlugin(this._kit);

  @override
  String get id => BuiltinPluginIds.quote;

  @override
  String get version => '0.3.0';

  @override
  void install(EmPluginApi api) {
    // 1. 注册长按菜单「引用」动作
    api.registerActionsFilter<Message>(
      ActionListIds.messageLongPress,
      (context, message, defaults) {
        final next = List<EmAction>.from(defaults);
        final action = EmAction(
          id: MessageLongPressActions.reply,
          label: '引用',
          icon: Icons.format_quote_outlined,
          perform: () async {
            _kit.dataLayer.quotingMessage.value = message;
          },
        );
        final idx =
            next.indexWhere((a) => a.id == MessageLongPressActions.reply);
        if (idx >= 0) {
          next[idx] = action;
        } else {
          next.insert(next.isNotEmpty ? 1 : 0, action);
        }
        return next;
      },
    );

    // 2. 注册发送前中间件：将待引用消息写入 ext['msgQuote']
    api.addBeforeSendMiddleware((Message message) async {
      final target = _kit.dataLayer.quotingMessage.value;
      if (target == null || target.conversationId != message.conversationId) {
        return message;
      }
      final senderName =
          _kit.dataLayer.getUser(target.from)?.nickname ?? target.from;
      final quoteRef = QuoteRef(
        msgId: target.messageId,
        msgSender: senderName,
        msgType: target.type,
        msgPreview: formatMessagePreview(target),
      );
      final nextExt = Map<String, String>.from(message.ext)
        ..['msgQuote'] = encodeQuoteRefToJson(quoteRef);
      // 消费引用状态，避免下一条消息误带上一次引用
      _kit.dataLayer.quotingMessage.value = null;
      return copyMessageWith(
        message,
        quote: quoteRef,
        ext: nextExt,
      );
    });

    // 3. 注册输入框上方插槽：展示引用预览条与取消按钮
    api.registerSlot<String>(SlotIds.composerTop, (context, convId, _) {
      return ValueListenableBuilder<Message?>(
        valueListenable: _kit.dataLayer.quotingMessage,
        builder: (ctx, quoting, __) {
          if (quoting == null || quoting.conversationId != convId) {
            return const SizedBox.shrink();
          }
          final sender =
              _kit.dataLayer.getUser(quoting.from)?.nickname ?? quoting.from;
          return Container(
            key: const Key('em_quote_preview_bar'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: EmColors.soft,
              border: Border(top: BorderSide(color: EmColors.line, width: 0.8)),
            ),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 28,
                  decoration: BoxDecoration(
                    color: EmColors.brand,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '引用 $sender',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: EmColors.brand,
                        ),
                      ),
                      Text(
                        formatMessagePreview(quoting),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: EmColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('em_quote_preview_close_btn'),
                  icon: const Icon(Icons.close, size: 18, color: EmColors.muted),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  onPressed: () {
                    _kit.dataLayer.quotingMessage.value = null;
                  },
                ),
              ],
            ),
          );
        },
      );
    });

    // 4. 注册气泡上方插槽：渲染引用块，点击派发 message.quoteTap 跳转高亮原消息
    api.registerSlot<Message>(SlotIds.messageBubbleTop, (context, message, _) {
      final quote = message.quote ?? parseQuoteRefFromExt(message.ext);
      if (quote == null) return null;
      final isSelf = message.direction == MessageDirection.send;
      return Padding(
        padding: EdgeInsets.only(
          bottom: 4,
          left: isSelf ? 44 : 44,
          right: isSelf ? 44 : 44,
        ),
        child: InkWell(
          key: Key('em_quote_block_${message.messageId}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            _kit.intents.emit(
              Intents.messageQuoteTap,
              MessageQuoteTapPayload(
                conversationId: message.conversationId,
                messageId: message.messageId,
                quotedMessageId: quote.msgId,
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: EmColors.soft,
              borderRadius: BorderRadius.circular(8),
              border: const Border(
                left: BorderSide(color: EmColors.brand, width: 3),
              ),
            ),
            child: Text(
              '${quote.msgSender}: ${quote.msgPreview}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: EmColors.muted),
            ),
          ),
        ),
      );
    });

    // 5. 默认绑定点击引用块意图：高亮原消息
    api.bindIntent(Intents.messageQuoteTap, (MessageQuoteTapPayload payload) {
      _kit.dataLayer.highlightMessage(payload.quotedMessageId);
    });
  }
}

/// 2. 内置消息编辑插件（builtin.edit）：
/// - 己方文本消息长按菜单提供「编辑」弹窗，确认后调用 [Ops.messageEdit]；
/// - 气泡下方展示「已编辑」轻量标注。
class BuiltinEditPlugin extends EmKitPlugin {
  final EmKit _kit;

  BuiltinEditPlugin(this._kit);

  @override
  String get id => BuiltinPluginIds.edit;

  @override
  String get version => '0.3.0';

  @override
  void install(EmPluginApi api) {
    api.declareRequiredOp(Ops.messageEdit.name);

    // 1. 接管长按菜单「编辑」动作
    api.registerActionsFilter<Message>(
      ActionListIds.messageLongPress,
      (context, message, defaults) {
        final isEditable = message.direction == MessageDirection.send &&
            message.type == MessageType.text;
        final next = List<EmAction>.from(defaults);
        final editAction = EmAction(
          id: MessageLongPressActions.edit,
          label: '编辑',
          icon: Icons.edit_outlined,
          visible: isEditable,
          perform: () async {
            final uiCtx = _resolveUiContext(_kit, context);
            if (uiCtx == null || !uiCtx.mounted) return;
            final newText = await _showEditDialog(uiCtx, message.text ?? '');
            if (newText == null ||
                newText.trim().isEmpty ||
                newText.trim() == message.text) {
              return;
            }
            try {
              await _kit.run(
                Ops.messageEdit,
                MessageEditInput(
                  messageId: message.messageId,
                  text: newText.trim(),
                ),
              );
              _kit.emitFeedback('info', '消息已更新');
            } catch (e) {
              _kit.emitFeedback('error', '编辑消息失败：$e');
            }
          },
        );
        final idx =
            next.indexWhere((a) => a.id == MessageLongPressActions.edit);
        if (idx >= 0) {
          next[idx] = editAction;
        } else if (isEditable) {
          next.add(editAction);
        }
        return next;
      },
    );

    // 2. 气泡下方展示「已编辑」标注
    api.registerSlot<Message>(
      SlotIds.messageBubbleBottom,
      (context, message, _) {
        if (message.isEdited != true) return null;
        final isSelf = message.direction == MessageDirection.send;
        return Padding(
          padding: EdgeInsets.only(
            top: 3,
            left: isSelf ? 0 : 44,
            right: isSelf ? 44 : 0,
          ),
          child: Align(
            alignment: isSelf ? Alignment.centerRight : Alignment.centerLeft,
            child: Text(
              '已编辑',
              key: Key('em_msg_edited_tag_${message.messageId}'),
              style: const TextStyle(fontSize: 11, color: EmColors.muted),
            ),
          ),
        );
      },
    );
  }

  /// 弹出文本消息编辑对话框
  Future<String?> _showEditDialog(BuildContext context, String initialText) {
    final controller = TextEditingController(text: initialText);
    return showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('编辑消息'),
        content: TextField(
          key: const Key('em_edit_message_input'),
          controller: controller,
          autofocus: true,
          maxLines: 4,
          minLines: 1,
          decoration: const InputDecoration(
            hintText: '输入新的消息内容',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('取消'),
          ),
          ElevatedButton(
            key: const Key('em_edit_message_confirm_btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(controller.text),
            style: ElevatedButton.styleFrom(
              backgroundColor: EmColors.brand,
              foregroundColor: Colors.white,
            ),
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}

/// 3. 内置消息置顶插件（builtin.pin）：
/// - 长按菜单提供「置顶 / 取消置顶」；
/// - 聊天页顶部横幅插槽（chat.banner）展示置顶预览条；
/// - 注册 [PageIds.pinnedMessages] 页面 [EmPinnedMessagesPage]。
class BuiltinPinPlugin extends EmKitPlugin {
  final EmKit _kit;

  BuiltinPinPlugin(this._kit);

  @override
  String get id => BuiltinPluginIds.pin;

  @override
  String get version => '0.3.0';

  @override
  void install(EmPluginApi api) {
    api.declareRequiredOp(Ops.messagePin.name);
    api.declareRequiredOp(Ops.messageUnpin.name);
    api.declareRequiredOp(Ops.messageLoadPinned.name);

    // 注册置顶消息列表页工厂
    api.registerPage(
      PageIds.pinnedMessages,
      (String conversationId, ConversationType type) => EmPinnedMessagesPage(
        conversationId: conversationId,
        conversationType: type,
      ),
    );

    // 接管长按菜单「置顶 / 取消置顶」
    api.registerActionsFilter<Message>(
      ActionListIds.messageLongPress,
      (context, message, defaults) {
        final pinned = _kit.dataLayer.isMessagePinned(
          message.conversationId,
          message.messageId,
        );
        final next = List<EmAction>.from(defaults);
        final pinAction = EmAction(
          id: MessageLongPressActions.pin,
          label: pinned ? '取消置顶' : '置顶',
          icon: pinned ? Icons.push_pin : Icons.push_pin_outlined,
          perform: () async {
            try {
              if (pinned) {
                await _kit.run(
                  Ops.messageUnpin,
                  MessageUnpinInput(messageId: message.messageId),
                );
                _kit.emitFeedback('info', '已取消置顶');
              } else {
                await _kit.run(
                  Ops.messagePin,
                  MessagePinInput(messageId: message.messageId),
                );
                _kit.emitFeedback('info', '消息已置顶');
              }
            } catch (e) {
              _kit.emitFeedback('error', '置顶操作失败：$e');
            }
          },
        );
        final idx = next.indexWhere((a) => a.id == MessageLongPressActions.pin);
        if (idx >= 0) {
          next[idx] = pinAction;
        } else {
          next.add(pinAction);
        }
        return next;
      },
    );

    // 注册聊天页顶部置顶横幅插槽
    api.registerSlot<String>(SlotIds.chatBanner, (context, convId, _) {
      return StreamBuilder<Map<String, List<PinnedMessageInfo>>>(
        stream: _kit.dataLayer.pinnedStream,
        initialData: {
          convId: _kit.dataLayer.getPinnedMessages(convId),
        },
        builder: (ctx, snapshot) {
          final items = snapshot.data?[convId] ?? const <PinnedMessageInfo>[];
          if (items.isEmpty) return const SizedBox.shrink();
          final latest = items.first;
          final msg = _kit.dataLayer.findMessage(latest.messageId);
          final preview = msg != null
              ? formatMessagePreview(msg)
              : '有一条置顶消息';
          return InkWell(
            key: const Key('em_pinned_banner'),
            onTap: () {
              final convType = _kit.dataLayer.activeConversationType ??
                  ConversationType.single;
              _kit.intents.emit(
                Intents.chatPinnedBannerTap,
                ChatPinnedBannerTapPayload(
                  conversationId: convId,
                  type: convType,
                ),
              );
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: const BoxDecoration(
                color: EmColors.brandSoft,
                border: Border(
                  bottom: BorderSide(color: EmColors.line, width: 0.8),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.push_pin_outlined,
                    size: 16,
                    color: EmColors.brand,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: EmColors.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${items.length} 条置顶',
                    style: const TextStyle(
                      fontSize: 12,
                      color: EmColors.brand,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: EmColors.brand,
                  ),
                ],
              ),
            ),
          );
        },
      );
    });

    // 默认绑定点击置顶横幅意图：打开置顶消息列表页
    api.bindIntent(
      Intents.chatPinnedBannerTap,
      (ChatPinnedBannerTapPayload payload) {
        unawaited(
          _pushPage<void>(
            _kit,
            EmPinnedMessagesPage(
              conversationId: payload.conversationId,
              conversationType: payload.type,
            ),
          ),
        );
      },
    );
  }
}

/// 4. 内置转发与多选插件（builtin.forward）：
/// - 单条转发（message.forward）；
/// - 多选模式与底部工具栏（逐条转发 / 合并转发 / 批量删除）；
/// - 合并转发卡片渲染器（MessageTypeIds.combine）与详情页 [EmCombineDetailPage]；
/// - 转发目标选择页 [EmForwardTargetPage]。
class BuiltinForwardPlugin extends EmKitPlugin {
  final EmKit _kit;

  BuiltinForwardPlugin(this._kit);

  @override
  String get id => BuiltinPluginIds.forward;

  @override
  String get version => '0.3.0';

  @override
  void install(EmPluginApi api) {
    api.declareRequiredOp(Ops.messageForward.name);
    api.declareRequiredOp(Ops.messageForwardCombine.name);
    api.declareRequiredOp(Ops.messageDownloadCombine.name);

    // 注册页面工厂
    api.registerPage(
      PageIds.forwardTarget,
      ({String title = '选择转发目标'}) => EmForwardTargetPage(title: title),
    );
    api.registerPage(
      PageIds.combineDetail,
      (String messageId, {String title = '聊天记录'}) => EmCombineDetailPage(
        messageId: messageId,
        title: title,
      ),
    );

    // 注册合并转发消息渲染器
    api.registerMessageRenderer(MessageTypeIds.combine, (context, message) {
      return EmCombineBubble(message: message, kit: _kit);
    });

    // 接管长按菜单「转发」与「多选」
    api.registerActionsFilter<Message>(
      ActionListIds.messageLongPress,
      (context, message, defaults) {
        final next = List<EmAction>.from(defaults);
        final forwardAction = EmAction(
          id: MessageLongPressActions.forward,
          label: '转发',
          icon: Icons.forward,
          perform: () async {
            final targets = await _pushPage<List<ForwardTarget>>(
              _kit,
              const EmForwardTargetPage(title: '转发给'),
              fallbackContext: context,
            );
            if (targets == null || targets.isEmpty) return;
            try {
              await _kit.run(
                Ops.messageForward,
                MessageForwardInput(
                  messageIds: [message.messageId],
                  targets: targets,
                ),
              );
              _kit.emitFeedback('info', '已转发给 ${targets.length} 个会话');
            } catch (e) {
              _kit.emitFeedback('error', '转发失败：$e');
            }
          },
        );
        final multiSelectAction = EmAction(
          id: MessageLongPressActions.multiSelect,
          label: '多选',
          icon: Icons.checklist_outlined,
          perform: () async {
            _kit.dataLayer.enterMultiSelectMode(
              initialMessageId: message.messageId,
            );
          },
        );

        final fIdx =
            next.indexWhere((a) => a.id == MessageLongPressActions.forward);
        if (fIdx >= 0) {
          next[fIdx] = forwardAction;
        } else {
          next.add(forwardAction);
        }

        final mIdx =
            next.indexWhere((a) => a.id == MessageLongPressActions.multiSelect);
        if (mIdx >= 0) {
          next[mIdx] = multiSelectAction;
        } else {
          next.add(multiSelectAction);
        }
        return next;
      },
    );

    // 注册输入框下方插槽：多选模式下渲染底部批量操作工具栏
    api.registerSlot<String>(SlotIds.composerBottom, (context, convId, _) {
      return ValueListenableBuilder<bool>(
        valueListenable: _kit.dataLayer.multiSelectMode,
        builder: (ctx, active, __) {
          if (!active) return const SizedBox.shrink();
          return ValueListenableBuilder<Set<String>>(
            valueListenable: _kit.dataLayer.selectedMessageIds,
            builder: (ctx2, selectedIds, ___) {
              final count = selectedIds.length;
              return Container(
                key: const Key('em_multiselect_toolbar'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: const BoxDecoration(
                  color: EmColors.surface,
                  border: Border(
                    top: BorderSide(color: EmColors.line, width: 0.8),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _MultiSelectActionBtn(
                        key: const Key('em_multiselect_forward_btn'),
                        icon: Icons.forward,
                        label: '逐条转发($count)',
                        enabled: count > 0,
                        onTap: () => _handleBatchForward(
                          ctx2,
                          selectedIds.toList(),
                          combine: false,
                        ),
                      ),
                      _MultiSelectActionBtn(
                        key: const Key('em_multiselect_combine_btn'),
                        icon: Icons.layers_outlined,
                        label: '合并转发',
                        enabled: count > 0,
                        onTap: () => _handleBatchForward(
                          ctx2,
                          selectedIds.toList(),
                          combine: true,
                        ),
                      ),
                      _MultiSelectActionBtn(
                        key: const Key('em_multiselect_delete_btn'),
                        icon: Icons.delete_outline,
                        label: '删除',
                        enabled: count > 0,
                        destructive: true,
                        onTap: () => _handleBatchDelete(selectedIds.toList()),
                      ),
                      _MultiSelectActionBtn(
                        key: const Key('em_multiselect_cancel_btn'),
                        icon: Icons.close,
                        label: '取消',
                        enabled: true,
                        onTap: () async => _kit.dataLayer.exitMultiSelectMode(),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
    });

    // 默认绑定点击合并转发卡片意图：打开聊天记录详情页
    api.bindIntent(
      Intents.messageCombineTap,
      (MessageCombineTapPayload payload) {
        final msg = _kit.dataLayer.findMessage(payload.messageId);
        final title = msg?.combine?.title ?? '聊天记录';
        unawaited(
          _pushPage<void>(
            _kit,
            EmCombineDetailPage(messageId: payload.messageId, title: title),
          ),
        );
      },
    );
  }

  /// 执行批量逐条转发或合并转发
  Future<void> _handleBatchForward(
    BuildContext context,
    List<String> messageIds, {
    required bool combine,
  }) async {
    if (messageIds.isEmpty) return;
    final targets = await _pushPage<List<ForwardTarget>>(
      _kit,
      EmForwardTargetPage(title: combine ? '合并转发给' : '逐条转发给'),
      fallbackContext: context,
    );
    if (targets == null || targets.isEmpty) return;
    try {
      if (combine) {
        // 按时间顺序生成合并转发摘要（最多 3 条）
        final msgs = messageIds
            .map(_kit.dataLayer.findMessage)
            .whereType<Message>()
            .toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
        final summary = msgs.take(3).map((m) {
          final sender = _kit.dataLayer.getUser(m.from)?.nickname ?? m.from;
          return '$sender: ${formatMessagePreview(m)}';
        }).join('\n');
        await _kit.run(
          Ops.messageForwardCombine,
          MessageForwardCombineInput(
            messageIds: msgs.map((m) => m.messageId).toList(),
            targets: targets,
            title: '聊天记录',
            summary: summary,
            compatibleText: '当前版本不支持查看合并转发消息',
          ),
        );
        _kit.emitFeedback('info', '已合并转发给 ${targets.length} 个会话');
      } else {
        await _kit.run(
          Ops.messageForward,
          MessageForwardInput(messageIds: messageIds, targets: targets),
        );
        _kit.emitFeedback('info', '已逐条转发 ${messageIds.length} 条消息');
      }
      _kit.dataLayer.exitMultiSelectMode();
    } catch (e) {
      _kit.emitFeedback('error', '转发失败：$e');
    }
  }

  /// 执行批量删除消息
  Future<void> _handleBatchDelete(List<String> messageIds) async {
    for (final id in messageIds) {
      await _kit.run(Ops.messageDelete, MessageDeleteInput(messageId: id));
    }
    _kit.dataLayer.exitMultiSelectMode();
    _kit.emitFeedback('info', '已删除 ${messageIds.length} 条消息');
  }
}

/// 多选工具栏按钮
class _MultiSelectActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool enabled;
  final bool destructive;
  final Future<void> Function() onTap;

  const _MultiSelectActionBtn({
    super.key,
    required this.icon,
    required this.label,
    required this.enabled,
    this.destructive = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = !enabled
        ? EmColors.muted.withValues(alpha: 0.45)
        : (destructive ? EmColors.badge : EmColors.ink);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: enabled ? () => unawaited(onTap()) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// 5. 内置消息举报插件（builtin.report）：
/// - 长按菜单提供「举报」动作；
/// - 注册 [PageIds.reportMessage] 页面 [EmReportMessagePage] 并提交 [Ops.messageReport]。
class BuiltinReportPlugin extends EmKitPlugin {
  final EmKit _kit;

  BuiltinReportPlugin(this._kit);

  @override
  String get id => BuiltinPluginIds.report;

  @override
  String get version => '0.3.0';

  @override
  void install(EmPluginApi api) {
    api.declareRequiredOp(Ops.messageReport.name);

    api.registerPage(
      PageIds.reportMessage,
      (String messageId) => EmReportMessagePage(messageId: messageId),
    );

    api.registerActionsFilter<Message>(
      ActionListIds.messageLongPress,
      (context, message, defaults) {
        final next = List<EmAction>.from(defaults);
        final reportAction = EmAction(
          id: MessageLongPressActions.report,
          label: '举报',
          icon: Icons.flag_outlined,
          perform: () async {
            await _pushPage<bool>(
              _kit,
              EmReportMessagePage(messageId: message.messageId),
              fallbackContext: context,
            );
          },
        );
        final idx =
            next.indexWhere((a) => a.id == MessageLongPressActions.report);
        if (idx >= 0) {
          next[idx] = reportAction;
        } else {
          next.add(reportAction);
        }
        return next;
      },
    );
  }
}
