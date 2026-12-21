import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_action.dart';
import '../core/em_kit.dart';
import '../generated/catalog.dart';
import 'em_chat_page.dart';
import 'em_contact_pages.dart';
import 'em_group_pages.dart';
import 'em_theme.dart';

/// 会话列表页面（PageIds.conversationList）。
/// 展示所有单聊与群聊会话，支持顶部搜索、圆角彩色头像、置顶高亮、免打扰、未读红点、长按与侧滑删除二次确认。
class EmConversationListPage extends StatefulWidget {
  /// 可选标题，默认「消息」
  final String title;

  /// 点击某会话时的回调（未传入时默认走 kit 导航进入聊天页）
  final void Function(Conversation conversation)? onConversationTap;

  /// 是否显示内置 AppBar（嵌入宿主页面时可设为 false）
  final bool showAppBar;

  const EmConversationListPage({
    super.key,
    this.title = '消息',
    this.onConversationTap,
    this.showAppBar = true,
  });

  @override
  State<EmConversationListPage> createState() => _EmConversationListPageState();
}

class _EmConversationListPageState extends State<EmConversationListPage> {
  final EmKit _kit = EmKit.instance;
  final TextEditingController _searchController = TextEditingController();
  String _keyword = '';

  @override
  void initState() {
    super.initState();
    // 进入页面时自动加载会话列表
    unawaited(
      _kit.run(Ops.conversationLoadList, const ConversationLoadListInput()),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
      case MessageType.combine:
        return '[聊天记录]';
    }
  }

  /// 执行删除会话（确保无论是否绑定 NavAdapter 都弹出二次确认弹窗）
  Future<bool> _confirmAndDeleteConversation(Conversation conv) async {
    if (_kit.navAdapter == null) {
      final confirmed = await showEmConfirmDialog(
        context,
        title: '删除会话',
        message: '确定要删除与「${conv.name ?? conv.conversationId}」的会话吗？',
        confirmText: '删除',
        destructive: true,
      );
      if (!confirmed) return false;
      await _kit.run(
        Ops.conversationDelete,
        ConversationDeleteInput(
          conversationId: conv.conversationId,
          type: conv.type,
          deleteMessages: true,
        ),
      );
      return true;
    }

    return _kit.runFlow(
      FlowNames.conversationDeleteFlow,
      ConversationDeleteFlowData(
        conversationId: conv.conversationId,
        type: conv.type,
      ),
    );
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
        icon: conv.isMuted
            ? Icons.notifications_active_outlined
            : Icons.notifications_off_outlined,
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
          final ok = await showEmConfirmDialog(
            context,
            title: '清空聊天记录',
            message: '确定清空该会话的本地聊天记录吗？',
            confirmText: '清空',
            destructive: true,
          );
          if (!ok) return;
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
          await _confirmAndDeleteConversation(conv);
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
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: EmColors.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 6),
            ...actions.map(
              (action) => ListTile(
                leading: action.icon != null
                    ? Icon(
                        action.icon,
                        color: action.style == EmActionStyle.destructive
                            ? EmColors.badge
                            : EmColors.ink,
                      )
                    : null,
                title: Text(
                  action.label,
                  style: TextStyle(
                    color: action.style == EmActionStyle.destructive
                        ? EmColors.badge
                        : EmColors.ink,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  unawaited(action.perform());
                },
              ),
            ),
            const SizedBox(height: 6),
          ],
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
    var inputId = '';
    final targetId = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('发起单聊'),
        content: TextFormField(
          key: const Key('em_new_chat_user_field'),
          onChanged: (v) => inputId = v,
          decoration: InputDecoration(
            hintText: '输入对方用户 ID',
            filled: true,
            fillColor: EmColors.soft,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消', style: TextStyle(color: EmColors.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(inputId.trim()),
            child: const Text(
              '开始聊天',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    final body = GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Column(
        children: [
          // 顶部搜索框
          Container(
            color: EmColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: EmSearchBar(
              fieldKey: const Key('em_conv_search_field'),
              controller: _searchController,
              hintText: '搜索会话或消息',
              onChanged: (v) => setState(() => _keyword = v.trim().toLowerCase()),
            ),
          ),
          const Divider(height: 1, color: EmColors.line),
          Expanded(
            child: StreamBuilder<List<Conversation>>(
              stream: _kit.dataLayer.conversationStream,
              initialData: _kit.dataLayer.conversations,
              builder: (context, snapshot) {
                final allItems = snapshot.data ?? const <Conversation>[];
                final items = _keyword.isEmpty
                    ? allItems
                    : allItems.where((conv) {
                        final name = (conv.name ?? conv.conversationId).toLowerCase();
                        final preview = _formatLastMessage(conv.lastMessage).toLowerCase();
                        return name.contains(_keyword) ||
                            conv.conversationId.toLowerCase().contains(_keyword) ||
                            preview.contains(_keyword);
                      }).toList();

                if (items.isEmpty) {
                  return Center(
                    child: Text(
                      _keyword.isEmpty ? '暂无会话' : '未找到匹配的会话',
                      style: const TextStyle(color: EmColors.muted, fontSize: 14),
                    ),
                  );
                }

                return RefreshIndicator(
                  color: EmColors.brand,
                  onRefresh: () => _kit.run(
                    Ops.conversationLoadList,
                    const ConversationLoadListInput(),
                  ),
                  child: ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(
                      height: 1,
                      indent: 76,
                      color: EmColors.line,
                    ),
                    itemBuilder: (context, index) {
                      final conv = items[index];
                      // 单聊优先从数据层用户缓存取最新昵称与头像，确保资料更新后即时生效
                      final peerUser = conv.type == ConversationType.single
                          ? _kit.dataLayer.getUser(conv.conversationId)
                          : null;
                      final displayName = (peerUser?.nickname != null &&
                              peerUser!.nickname!.isNotEmpty)
                          ? peerUser.nickname!
                          : (conv.name ?? conv.conversationId);
                      final displayAvatarUrl = (peerUser?.avatarUrl != null &&
                              peerUser!.avatarUrl!.isNotEmpty)
                          ? peerUser.avatarUrl
                          : conv.avatarUrl;
                      final timeText = formatEmTimestamp(
                        conv.lastMessageAt > 0
                            ? conv.lastMessageAt
                            : conv.lastMessage?.timestamp,
                      );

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
                                  child: Icon(
                                    Icons.push_pin,
                                    size: 13,
                                    color: EmColors.brand,
                                  ),
                                ),
                              if (timeText.isNotEmpty)
                                Text(
                                  timeText,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: EmColors.muted,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (conv.isMuted)
                                const Padding(
                                  padding: EdgeInsets.only(right: 4),
                                  child: Icon(
                                    Icons.notifications_off_outlined,
                                    size: 14,
                                    color: EmColors.muted,
                                  ),
                                ),
                              EmUnreadBadge(
                                count: conv.unreadCount,
                                muted: conv.isMuted,
                              ),
                            ],
                          ),
                        ],
                      );

                      final tile = Container(
                        // 置顶会话使用柔和浅绿高亮底色
                        color: conv.isPinned ? EmColors.soft : EmColors.surface,
                        child: ListTile(
                          key: Key('em_conv_${conv.conversationId}'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          leading: EmAvatar(
                            name: displayName,
                            seed: conv.conversationId,
                            avatarUrl: displayAvatarUrl,
                            isGroup: conv.type == ConversationType.group,
                            size: 46,
                            borderRadius: 12,
                          ),
                          title: Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: EmColors.ink,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              _formatLastMessage(conv.lastMessage),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: EmColors.muted,
                              ),
                            ),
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

                      // 支持侧滑删除（带二次确认）
                      if (_kit.config.conversationTriggerStyle !=
                          EmConversationTriggerStyle.longPress) {
                        return Dismissible(
                          key: ValueKey('dismiss_${conv.conversationId}'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            color: EmColors.badge,
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 22),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.delete_outline, color: Colors.white),
                                SizedBox(height: 2),
                                Text(
                                  '删除',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          confirmDismiss: (_) => _confirmAndDeleteConversation(conv),
                          child: tile,
                        );
                      }
                      return tile;
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );

    if (!widget.showAppBar) return body;

    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          PopupMenuButton<String>(
            key: const Key('em_conv_add_menu'),
            icon: const Icon(Icons.add_circle_outline, color: EmColors.ink),
            color: EmColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (value) {
              if (value == 'create_group') {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const EmCreateGroupPage(),
                  ),
                );
              } else if (value == 'add_contact') {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const EmAddContactPage(),
                  ),
                );
              } else if (value == 'new_chat') {
                unawaited(_showNewChatDialog());
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'create_group',
                child: Row(
                  children: [
                    Icon(Icons.group_add_outlined, size: 19, color: EmColors.ink),
                    SizedBox(width: 10),
                    Text('发起群聊'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'add_contact',
                child: Row(
                  children: [
                    Icon(Icons.person_add_alt_1_outlined, size: 19, color: EmColors.ink),
                    SizedBox(width: 10),
                    Text('添加好友'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'new_chat',
                child: Row(
                  children: [
                    Icon(Icons.chat_bubble_outline, size: 19, color: EmColors.ink),
                    SizedBox(width: 10),
                    Text('发起单聊'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: body,
    );
  }
}
