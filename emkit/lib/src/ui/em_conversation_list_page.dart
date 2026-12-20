import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_action.dart';
import '../core/em_kit.dart';
import '../generated/catalog.dart';
import 'em_chat_page.dart';

/// 会话列表页面（PageIds.conversationList）。
/// 展示所有单聊与群聊会话，支持置顶、免打扰、未读数角标、消息摘要、长按与侧滑操作。
class EmConversationListPage extends StatefulWidget {
  /// 可选标题，默认"会话"
  final String title;

  /// 点击某会话时的回调（未传入时默认走 kit 导航进入聊天页）
  final void Function(Conversation conversation)? onConversationTap;

  /// 是否显示内置 AppBar（嵌入宿主页面时可设为 false）
  final bool showAppBar;

  const EmConversationListPage({
    super.key,
    this.title = '会话',
    this.onConversationTap,
    this.showAppBar = true,
  });

  @override
  State<EmConversationListPage> createState() => _EmConversationListPageState();
}

class _EmConversationListPageState extends State<EmConversationListPage> {
  final EmKit _kit = EmKit.instance;

  @override
  void initState() {
    super.initState();
    // 进入页面时自动加载会话列表
    unawaited(
      _kit.run(Ops.conversationLoadList, const ConversationLoadListInput()),
    );
  }

  /// 生成最后一条消息的摘要文案（覆盖一期 7 种消息类型）
  String _formatLastMessage(Message? msg) {
    if (msg == null) return '暂无消息';
    switch (msg.type) {
      case MessageType.text:
        return msg.text ?? '';
      case MessageType.image:
        return '[图片]';
      case MessageType.voice:
        return '[语音]';
      case MessageType.video:
        return '[视频]';
      case MessageType.file:
        return '[文件] ${msg.attachment?.fileName ?? ''}';
      case MessageType.location:
        return '[位置] ${msg.location?.name ?? ''}';
      case MessageType.userCard:
        return '[名片] ${msg.card?.nickname ?? msg.card?.userId ?? ''}';
    }
  }

  /// 构建会话长按菜单默认动作列表，并经过 ActionListIds.conversationLongPress 扩展点过滤
  List<EmAction> _buildLongPressActions(BuildContext context, Conversation conv) {
    final defaults = <EmAction>[
      EmAction(
        id: ConversationLongPressActions.pin,
        label: conv.isPinned ? '取消置顶' : '置顶会话',
        icon: Icons.push_pin_outlined,
        perform: () async {
          await _kit.run(
            Ops.conversationSetPinned,
            ConversationSetPinnedInput(
              conversationId: conv.conversationId,
              type: conv.type,
              pinned: !conv.isPinned,
            ),
          );
        },
      ),
      EmAction(
        id: ConversationLongPressActions.mute,
        label: conv.isMuted ? '取消免打扰' : '消息免打扰',
        icon: conv.isMuted ? Icons.notifications_active : Icons.notifications_off,
        perform: () async {
          await _kit.run(
            Ops.conversationSetMuted,
            ConversationSetMutedInput(
              conversationId: conv.conversationId,
              type: conv.type,
              muted: !conv.isMuted,
            ),
          );
        },
      ),
      EmAction(
        id: ConversationLongPressActions.markRead,
        label: '标为已读',
        icon: Icons.mark_chat_read_outlined,
        visible: conv.unreadCount > 0,
        perform: () async {
          await _kit.run(
            Ops.conversationMarkRead,
            ConversationMarkReadInput(
              conversationId: conv.conversationId,
              type: conv.type,
            ),
          );
        },
      ),
      EmAction(
        id: ConversationLongPressActions.clearMessages,
        label: '清空聊天记录',
        icon: Icons.cleaning_services_outlined,
        perform: () async {
          await _kit.run(
            Ops.conversationClearMessages,
            ConversationClearMessagesInput(
              conversationId: conv.conversationId,
              type: conv.type,
            ),
          );
        },
      ),
      EmAction(
        id: ConversationLongPressActions.delete,
        label: '删除会话',
        icon: Icons.delete_outline,
        style: EmActionStyle.destructive,
        perform: () async {
          await _kit.runFlow(
            FlowNames.conversationDeleteFlow,
            ConversationDeleteFlowData(
              conversationId: conv.conversationId,
              type: conv.type,
            ),
          );
        },
      ),
    ];

    return _kit.resolveActions<Conversation>(
      ActionListIds.conversationLongPress,
      context,
      conv,
      defaults,
    );
  }

  /// 弹出底部面板呈现会话操作菜单
  void _showConversationMenu(BuildContext context, Conversation conv) {
    final actions = _buildLongPressActions(context, conv);
    if (actions.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: actions
              .map(
                (action) => ListTile(
                  leading: action.icon != null
                      ? Icon(
                          action.icon,
                          color: action.style == EmActionStyle.destructive
                              ? Colors.red
                              : null,
                        )
                      : null,
                  title: Text(
                    action.label,
                    style: action.style == EmActionStyle.destructive
                        ? const TextStyle(color: Colors.red)
                        : null,
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(action.perform());
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  /// 点击会话：若宿主绑定了 conversation.tap 意图则派发意图，否则默认打开聊天页
  void _handleTap(Conversation conv) {
    if (widget.onConversationTap != null) {
      widget.onConversationTap!(conv);
      return;
    }
    if (_kit.intents.hasBinding(Intents.conversationTap)) {
      _kit.intents.emit(
        Intents.conversationTap,
        ConversationTapPayload(
          conversationId: conv.conversationId,
          type: conv.type,
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EmChatPage(
          conversationId: conv.conversationId,
          conversationType: conv.type,
          title: conv.name ?? conv.conversationId,
        ),
      ),
    );
  }

  /// 发起新单聊对话框
  Future<void> _showNewChatDialog() async {
    final controller = TextEditingController();
    final targetId = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('发起单聊'),
        content: TextField(
          key: const Key('em_new_chat_user_field'),
          controller: controller,
          decoration: const InputDecoration(hintText: '输入对方用户 ID'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('开始聊天'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (targetId != null && targetId.isNotEmpty && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EmChatPage(
            conversationId: targetId,
            conversationType: ConversationType.single,
            title: _kit.dataLayer.getUser(targetId)?.nickname ?? targetId,
          ),
        ),
      );
    }
  }

  /// 创建新群聊对话框
  Future<void> _showCreateGroupDialog() async {
    final nameController = TextEditingController();
    final membersController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('创建群聊'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(hintText: '群名称'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: membersController,
              decoration: const InputDecoration(hintText: '初始成员 ID（逗号分隔，可选）'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('创建'),
          ),
        ],
      ),
    );
    final groupName = nameController.text.trim();
    final memberIds = membersController.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    nameController.dispose();
    membersController.dispose();

    if (confirmed == true && groupName.isNotEmpty && mounted) {
      final out = await _kit.run(
        Ops.groupCreate,
        GroupCreateInput(
          name: groupName,
          memberIds: memberIds,
          allowMemberInvite: true,
        ),
      );
      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => EmChatPage(
              conversationId: out.groupId,
              conversationType: ConversationType.group,
              title: groupName,
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = StreamBuilder<List<Conversation>>(
      stream: _kit.dataLayer.conversationStream,
      initialData: _kit.dataLayer.conversations,
      builder: (context, snapshot) {
        final items = snapshot.data ?? const [];
        if (items.isEmpty) {
          return const Center(
            child: Text('暂无会话', style: TextStyle(color: Colors.grey)),
          );
        }
        return RefreshIndicator(
          onRefresh: () => _kit.run(
            Ops.conversationLoadList,
            const ConversationLoadListInput(),
          ),
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
            itemBuilder: (context, index) {
              final conv = items[index];
              final displayName = conv.name ?? conv.conversationId;
              final defaultTrailing = Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (conv.isPinned)
                        const Padding(
                          padding: EdgeInsets.only(right: 4),
                          child: Icon(Icons.push_pin, size: 14, color: Colors.blue),
                        ),
                      if (conv.isMuted)
                        const Icon(
                          Icons.notifications_off,
                          size: 14,
                          color: Colors.grey,
                        ),
                    ],
                  ),
                  if (conv.unreadCount > 0) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: conv.isMuted ? Colors.grey : Colors.red,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        conv.unreadCount > 99 ? '99+' : '${conv.unreadCount}',
                        style: const TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ),
                  ],
                ],
              );

              final tile = Container(
                color: conv.isPinned ? Colors.blue.withValues(alpha: 0.04) : null,
                child: ListTile(
                  key: Key('em_conv_${conv.conversationId}'),
                  leading: CircleAvatar(
                    backgroundColor: conv.type == ConversationType.group
                        ? Colors.indigo.shade100
                        : Colors.blue.shade100,
                    child: Icon(
                      conv.type == ConversationType.group
                          ? Icons.group
                          : Icons.person,
                      color: Colors.black87,
                    ),
                  ),
                  title: Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    _formatLastMessage(conv.lastMessage),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: _kit.renderSlot<Conversation>(
                    SlotIds.conversationItemTrailing,
                    context,
                    conv,
                    defaultTrailing,
                  ),
                  onTap: () => _handleTap(conv),
                  onLongPress: _kit.config.conversationTriggerStyle ==
                          EmConversationTriggerStyle.swipe
                      ? null
                      : () => _showConversationMenu(context, conv),
                ),
              );

              // 支持侧滑删除（按配置开关）
              if (_kit.config.conversationTriggerStyle !=
                  EmConversationTriggerStyle.longPress) {
                return Dismissible(
                  key: ValueKey('dismiss_${conv.conversationId}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: Colors.red,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(Icons.delete, color: Colors.white),
                  ),
                  confirmDismiss: (_) async {
                    final completed = await _kit.runFlow(
                      FlowNames.conversationDeleteFlow,
                      ConversationDeleteFlowData(
                        conversationId: conv.conversationId,
                        type: conv.type,
                      ),
                    );
                    return completed;
                  },
                  child: tile,
                );
              }
              return tile;
            },
          ),
        );
      },
    );

    if (!widget.showAppBar) return body;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          PopupMenuButton<String>(
            key: const Key('em_conv_add_menu'),
            icon: const Icon(Icons.add),
            onSelected: (value) {
              if (value == 'new_chat') {
                unawaited(_showNewChatDialog());
              } else if (value == 'create_group') {
                unawaited(_showCreateGroupDialog());
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'new_chat', child: Text('发起单聊')),
              PopupMenuItem(value: 'create_group', child: Text('创建群聊')),
            ],
          ),
        ],
      ),
      body: body,
    );
  }
}
