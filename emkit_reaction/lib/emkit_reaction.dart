/// emkit_reaction - 环信 UIKit 5.x Flutter 表情回应独立插件（plugin.reaction）
library;

import 'dart:async';

import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;

/// 表情回应独立插件（id: `plugin.reaction`）。
/// 提供长按菜单快捷表情栏、消息气泡下方回应胶囊（计数/高亮/点击切换）与回应成员详情弹窗。
class EmReactionPlugin extends EmKitPlugin {
  /// 默认快捷表情列表
  static const List<String> defaultQuickEmojis = <String>[
    '👍',
    '❤️',
    '😂',
    '😮',
    '😢',
    '🙏',
    '🎉',
    '🔥',
  ];

  /// 宿主可自定义的快捷表情列表
  final List<String> quickEmojis;

  /// 目标 EmKit 单例（默认使用全局单例）
  final EmKit _kit;

  EmReactionPlugin({
    this.quickEmojis = defaultQuickEmojis,
    EmKit? kit,
  }) : _kit = kit ?? EmKit.instance;

  @override
  String get id => 'plugin.reaction';

  @override
  String get version => '0.3.0';

  @override
  void install(EmPluginApi api) {
    // 声明所需核心 Op，setup 阶段自动校验
    api.declareRequiredOp(Ops.messageReactionAdd.name);
    api.declareRequiredOp(Ops.messageReactionRemove.name);
    api.declareRequiredOp(Ops.messageReactionDetail.name);

    // 1. 接管长按菜单「表情回应」入口
    api.registerActionsFilter<Message>(
      ActionListIds.messageLongPress,
      (context, message, defaults) {
        final next = List<EmAction>.from(defaults);
        final reactionAction = EmAction(
          id: MessageLongPressActions.reaction,
          label: '表情回应',
          icon: Icons.emoji_emotions_outlined,
          perform: () async {
            final uiCtx = _resolveContext(context);
            if (uiCtx == null || !uiCtx.mounted) return;
            await _showQuickEmojiBar(uiCtx, message);
          },
        );
        final idx =
            next.indexWhere((a) => a.id == MessageLongPressActions.reaction);
        if (idx >= 0) {
          next[idx] = reactionAction;
        } else {
          next.add(reactionAction);
        }
        return next;
      },
    );

    // 2. 注册气泡下方插槽：渲染表情回应胶囊列表（点击切换、长按查看成员详情）
    api.registerSlot<Message>(
      SlotIds.messageBubbleBottom,
      (context, message, _) {
        final reactions = message.reactions ??
            _kit.dataLayer.getReactions(message.messageId);
        if (reactions.isEmpty) return null;
        final isSelf = message.direction == MessageDirection.send;
        return Padding(
          padding: EdgeInsets.only(
            top: 4,
            left: isSelf ? 0 : 44,
            right: isSelf ? 44 : 0,
          ),
          child: Align(
            alignment: isSelf ? Alignment.centerRight : Alignment.centerLeft,
            child: Wrap(
              key: Key('em_reaction_bar_${message.messageId}'),
              spacing: 6,
              runSpacing: 4,
              children: reactions.map((item) {
                final highlighted = item.isAddedBySelf;
                return InkWell(
                  key: Key(
                    'em_reaction_chip_${message.messageId}_${item.reaction}',
                  ),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => unawaited(
                    _toggleReaction(
                      message.messageId,
                      item.reaction,
                      currentlyAdded: highlighted,
                    ),
                  ),
                  onLongPress: () => unawaited(
                    _showReactionDetailSheet(context, message.messageId, item),
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color:
                          highlighted ? EmColors.brandSoft : EmColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: highlighted ? EmColors.brand : EmColors.line,
                        width: highlighted ? 1.1 : 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.reaction,
                          style: const TextStyle(fontSize: 13),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${item.count}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: highlighted ? EmColors.brand : EmColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }

  /// 解析当前可用 BuildContext
  BuildContext? _resolveContext(BuildContext fallback) {
    final adapter = _kit.navAdapter;
    if (adapter is FlutterNavAdapter &&
        adapter.navigatorKey.currentContext != null) {
      return adapter.navigatorKey.currentContext;
    }
    return fallback;
  }

  /// 切换指定消息的某个表情回应（已添加则移除，未添加则添加）
  Future<void> _toggleReaction(
    String messageId,
    String reaction, {
    required bool currentlyAdded,
  }) async {
    try {
      if (currentlyAdded) {
        await _kit.run(
          Ops.messageReactionRemove,
          MessageReactionRemoveInput(messageId: messageId, reaction: reaction),
        );
      } else {
        await _kit.run(
          Ops.messageReactionAdd,
          MessageReactionAddInput(messageId: messageId, reaction: reaction),
        );
      }
    } catch (e) {
      _kit.emitFeedback('error', '表情回应操作失败：$e');
    }
  }

  /// 弹出底部快捷表情栏供选择
  Future<void> _showQuickEmojiBar(BuildContext context, Message message) async {
    final existing = _kit.dataLayer.getReactions(message.messageId);
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '选择表情回应',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: EmColors.ink,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                key: const Key('em_reaction_quick_bar'),
                spacing: 10,
                runSpacing: 10,
                children: quickEmojis.map((emoji) {
                  final added = existing.any(
                    (r) => r.reaction == emoji && r.isAddedBySelf,
                  );
                  return InkWell(
                    key: Key('em_reaction_pick_$emoji'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      unawaited(
                        _toggleReaction(
                          message.messageId,
                          emoji,
                          currentlyAdded: added,
                        ),
                      );
                    },
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: added ? EmColors.brandSoft : EmColors.soft,
                        borderRadius: BorderRadius.circular(12),
                        border: added
                            ? Border.all(color: EmColors.brand, width: 1.2)
                            : null,
                      ),
                      child: Text(emoji, style: const TextStyle(fontSize: 22)),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 弹出表情回应成员详情弹窗
  Future<void> _showReactionDetailSheet(
    BuildContext context,
    String messageId,
    ReactionItem item,
  ) async {
    List<String> users = item.userList;
    try {
      final detail = await _kit.run(
        Ops.messageReactionDetail,
        MessageReactionDetailInput(
          messageId: messageId,
          reaction: item.reaction,
          limit: 50,
        ),
      );
      if (detail.userIds.isNotEmpty) {
        users = detail.userIds;
      }
    } catch (_) {
      // 详情接口异常时回退展示缓存成员列表
    }
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(item.reaction, style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 8),
                  Text(
                    '回应成员 (${item.count})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: EmColors.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (users.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: Text(
                      '暂无成员详情',
                      style: TextStyle(color: EmColors.muted, fontSize: 13),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: users.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: EmColors.line),
                    itemBuilder: (_, idx) {
                      final uid = users[idx];
                      final user = _kit.dataLayer.getUser(uid);
                      final name = (user?.nickname?.isNotEmpty ?? false)
                          ? user!.nickname!
                          : uid;
                      return ListTile(
                        dense: true,
                        leading: EmAvatar(
                          name: name,
                          seed: uid,
                          avatarUrl: user?.avatarUrl,
                          size: 32,
                          borderRadius: 8,
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(
                            fontSize: 14,
                            color: EmColors.ink,
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
