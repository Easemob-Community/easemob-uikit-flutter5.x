import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter/services.dart';

import '../core/em_action.dart';
import '../core/em_kit.dart';
import '../generated/catalog.dart';
import 'em_composer_plus_grid.dart';
import 'em_contact_pages.dart';
import 'em_group_pages.dart';
import 'em_theme.dart';

/// 聊天页（PageIds.chat），支持单聊与群聊。
/// 完整对齐设计稿：键盘避让、点击空白收起键盘、左右圆角头像与翡翠绿/白底微直角气泡、
/// 长按消息菜单（复制/撤回/删除/翻译占位等）、底部语音/输入框/表情/+或发送按钮、4×2 白底图标卡片加号面板。
class EmChatPage extends StatefulWidget {
  final String conversationId;
  final ConversationType conversationType;
  final String? title;

  const EmChatPage({
    super.key,
    required this.conversationId,
    required this.conversationType,
    this.title,
  });

  @override
  State<EmChatPage> createState() => _EmChatPageState();
}

class _EmChatPageState extends State<EmChatPage> {
  final EmKit _kit = EmKit.instance;
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  // 是否展开底部 4×2 加号面板
  bool _plusPanelOpen = false;
  // 是否展开底部快捷表情面板
  bool _emojiPanelOpen = false;
  // 是否处于按住说话语音输入模式
  bool _voiceMode = false;
  // 标记输入框当前是否有非空文字（用于控制右侧显示「发送」或「+」）
  bool _hasInputText = false;

  static const List<String> _quickEmojis = [
    '😀', '😂', '🥰', '😎', '🤔', '👍', '👏', '🎉',
    '❤️', '🔥', '🙏', '🤝', '😅', '😭', '😮', '👌',
  ];

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_onInputChanged);
    _inputFocusNode.addListener(_onFocusChanged);
    // 激活当前会话的消息窗口并加载历史消息 + 清除未读数
    _kit.dataLayer.activateMessageWindow(
      widget.conversationId,
      widget.conversationType,
    );
    unawaited(_initChat());
  }

  void _onInputChanged() {
    final hasText = _inputController.text.trim().isNotEmpty;
    if (hasText != _hasInputText) {
      setState(() => _hasInputText = hasText);
    }
  }

  void _onFocusChanged() {
    if (_inputFocusNode.hasFocus && (_plusPanelOpen || _emojiPanelOpen)) {
      setState(() {
        _plusPanelOpen = false;
        _emojiPanelOpen = false;
      });
    }
  }

  Future<void> _initChat() async {
    await _kit.run(
      Ops.messageLoadHistory,
      MessageLoadHistoryInput(
        conversationId: widget.conversationId,
        type: widget.conversationType,
        limit: 30,
      ),
    );
    await _kit.run(
      Ops.conversationMarkRead,
      ConversationMarkReadInput(
        conversationId: widget.conversationId,
        type: widget.conversationType,
      ),
    );
    // 静默拉取会话置顶消息，驱动顶部置顶横幅刷新
    try {
      await _kit.run(
        Ops.messageLoadPinned,
        MessageLoadPinnedInput(
          conversationId: widget.conversationId,
          type: widget.conversationType,
        ),
      );
    } catch (_) {}
    // 批量补齐当前会话参与者与历史消息发送者（含当前登录用户自己）的头像与昵称
    _ensureProfilesForMessages(_kit.dataLayer.messages);
    _scrollToBottom();
  }

  /// 收集当前消息列表及会话中缺失资料的用户 ID（含当前登录用户），批量触发资料拉取
  void _ensureProfilesForMessages(List<Message> messages) {
    final ids = <String>{
      if (_kit.currentUserId != null && _kit.currentUserId!.isNotEmpty)
        _kit.currentUserId!,
      if (widget.conversationType == ConversationType.single)
        widget.conversationId,
      for (final m in messages)
        if (m.from.isNotEmpty) m.from,
    };
    final missing = ids.where(_kit.dataLayer.needsUserProfile).toList();
    if (missing.isNotEmpty) {
      unawaited(_kit.ensureUserProfiles(missing));
    }
  }

  /// 滚动消息列表到底部
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// 收起键盘以及底部的加号/表情面板
  void _dismissKeyboardAndPanels() {
    FocusScope.of(context).unfocus();
    if (_plusPanelOpen || _emojiPanelOpen) {
      setState(() {
        _plusPanelOpen = false;
        _emojiPanelOpen = false;
      });
    }
  }

  @override
  void dispose() {
    _kit.dataLayer.closeMessageWindow();
    _inputController.removeListener(_onInputChanged);
    _inputFocusNode.removeListener(_onFocusChanged);
    _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// 发送文本消息
  Future<void> _sendText() async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    _inputController.clear();

    final now = DateTime.now().millisecondsSinceEpoch;
    final msg = Message(
      messageId: 'local-$now',
      localId: 'local-$now',
      conversationId: widget.conversationId,
      conversationType: widget.conversationType,
      from: _kit.currentUserId ?? '',
      to: widget.conversationId,
      type: MessageType.text,
      text: text,
      timestamp: now,
      localTimestamp: now,
      status: MessageStatus.sending,
      direction: MessageDirection.send,
      ext: const {},
    );
    await _kit.run(Ops.messageSend, MessageSendInput(message: msg));
    _scrollToBottom();
  }

  /// 构建加号面板默认动作（4×2 网格，保留一期与后续期全部 9 个入口）
  List<EmAction> _buildPlusActions(BuildContext context) {
    EmAction item(String id, String label, IconData icon) {
      return EmAction(
        id: id,
        label: label,
        icon: icon,
        placement: EmActionPlacement.grid,
        perform: () async {
          setState(() => _plusPanelOpen = false);
          _kit.intents.emit(
            Intents.composerPlusAction,
            ComposerPlusActionPayload(
              actionId: id,
              conversationId: widget.conversationId,
              type: widget.conversationType,
            ),
          );
        },
      );
    }

    final defaults = [
      item(ComposerPlusActions.image, '相册', Icons.photo_library_outlined),
      item(ComposerPlusActions.camera, '拍摄', Icons.camera_alt_outlined),
      item(ComposerPlusActions.video, '视频', Icons.videocam_outlined),
      item(ComposerPlusActions.file, '文件', Icons.insert_drive_file_outlined),
      item(ComposerPlusActions.location, '位置', Icons.location_on_outlined),
      item(ComposerPlusActions.card, '名片', Icons.contact_page_outlined),
      item(ComposerPlusActions.quickReply, '快捷回复', Icons.bolt_outlined),
      item(ComposerPlusActions.callAudio, '语音通话', Icons.call_outlined),
      item(ComposerPlusActions.callVideo, '视频通话', Icons.video_call_outlined),
    ];

    return _kit.resolveActions<String>(
      ActionListIds.composerPlus,
      context,
      widget.conversationId,
      defaults,
    );
  }

  /// 构建消息长按默认菜单（复制/撤回/删除/翻译占位等）
  List<EmAction> _buildMessageLongPressActions(
    BuildContext context,
    Message msg,
  ) {
    final isSelf = msg.direction == MessageDirection.send;
    final defaults = <EmAction>[
      if (msg.type == MessageType.text && (msg.text?.isNotEmpty ?? false))
        EmAction(
          id: MessageLongPressActions.copy,
          label: '复制',
          icon: Icons.copy_outlined,
          perform: () async {
            await Clipboard.setData(ClipboardData(text: msg.text!));
            _kit.emitFeedback('info', '已复制到剪贴板');
          },
        ),
      if (isSelf)
        EmAction(
          id: MessageLongPressActions.recall,
          label: '撤回',
          icon: Icons.undo,
          perform: () async {
            if (_kit.navAdapter == null) {
              final ok = await showEmConfirmDialog(
                context,
                title: '撤回消息',
                message: '确定撤回这条消息吗？',
                confirmText: '撤回',
              );
              if (!ok) return;
              await _kit.run(
                Ops.messageRecall,
                MessageRecallInput(messageId: msg.messageId),
              );
              return;
            }
            await _kit.runFlow(
              FlowNames.messageRecallFlow,
              MessageRecallFlowData(messageId: msg.messageId),
            );
          },
        ),
      EmAction(
        id: MessageLongPressActions.delete,
        label: '删除',
        icon: Icons.delete_outline,
        style: EmActionStyle.destructive,
        perform: () async {
          await _kit.run(
            Ops.messageDelete,
            MessageDeleteInput(messageId: msg.messageId),
          );
        },
      ),
      // 后续期入口：翻译/转发/表情回应/置顶/编辑/举报
      EmAction(
        id: MessageLongPressActions.translate,
        label: '翻译',
        icon: Icons.translate,
        perform: () async =>
            _kit.emitFeatureUnavailable(FeatureIds.messageTranslate),
      ),
      EmAction(
        id: MessageLongPressActions.forward,
        label: '转发',
        icon: Icons.forward,
        perform: () async =>
            _kit.emitFeatureUnavailable(FeatureIds.messageForward),
      ),
      EmAction(
        id: MessageLongPressActions.reaction,
        label: '表情回应',
        icon: Icons.emoji_emotions_outlined,
        perform: () async =>
            _kit.emitFeatureUnavailable(FeatureIds.messageReaction),
      ),
      EmAction(
        id: MessageLongPressActions.pin,
        label: '置顶',
        icon: Icons.push_pin_outlined,
        perform: () async => _kit.emitFeatureUnavailable(FeatureIds.messagePin),
      ),
      EmAction(
        id: MessageLongPressActions.edit,
        label: '编辑',
        icon: Icons.edit_outlined,
        visible: isSelf && msg.type == MessageType.text,
        perform: () async => _kit.emitFeatureUnavailable(FeatureIds.messageEdit),
      ),
      EmAction(
        id: MessageLongPressActions.report,
        label: '举报',
        icon: Icons.flag_outlined,
        perform: () async =>
            _kit.emitFeatureUnavailable(FeatureIds.messageReport),
      ),
      if (widget.conversationType == ConversationType.group)
        EmAction(
          id: MessageLongPressActions.thread,
          label: '话题',
          icon: Icons.forum_outlined,
          perform: () async =>
              _kit.emitFeatureUnavailable(FeatureIds.messageThread),
        ),
    ];

    return _kit.resolveActions<Message>(
      ActionListIds.messageLongPress,
      context,
      msg,
      defaults,
    );
  }

  /// 长按消息弹出底部操作菜单
  void _showMessageMenu(BuildContext context, Message msg) {
    final actions = _buildMessageLongPressActions(context, msg);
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
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: actions
                    .map(
                      (action) => ListTile(
                        key: Key('em_msg_action_${action.id}'),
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
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  /// 渲染单条消息主体内容（优先匹配全局注册的消息渲染器）
  Widget _buildMessageContent(BuildContext context, Message msg) {
    final customRenderer = _kit.getMessageRenderer(msg.type.value);
    if (customRenderer != null) {
      return customRenderer(context, msg);
    }
    // 默认文本气泡
    final isSelf = msg.direction == MessageDirection.send;
    return Text(
      msg.text ?? '[${msg.type.value}]',
      style: TextStyle(
        color: isSelf ? Colors.white : EmColors.ink,
        fontSize: 15,
        height: 1.4,
      ),
    );
  }

  /// 渲染消息状态指示（sending / failed）
  Widget _buildStatusIndicator(Message msg) {
    if (msg.direction != MessageDirection.send) return const SizedBox.shrink();
    switch (msg.status) {
      case MessageStatus.sending:
        return const Padding(
          padding: EdgeInsets.only(right: 6),
          child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: EmColors.brand,
            ),
          ),
        );
      case MessageStatus.failed:
        return IconButton(
          padding: const EdgeInsets.only(right: 4),
          constraints: const BoxConstraints(),
          icon: const Icon(Icons.error, color: EmColors.badge, size: 18),
          onPressed: () {
            unawaited(
              _kit.run(
                Ops.messageResend,
                MessageResendInput(messageId: msg.messageId),
              ),
            );
          },
        );
      default:
        return const SizedBox.shrink();
    }
  }

  /// 点击右上角资料按钮进入群详情或用户资料页
  void _openInfoPage() {
    if (widget.conversationType == ConversationType.group) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EmGroupDetailPage(groupId: widget.conversationId),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EmUserProfilePage(userId: widget.conversationId),
        ),
      );
    }
  }

  /// 构建快捷表情选择面板
  Widget _buildEmojiPanel() {
    return Container(
      key: const Key('em_composer_emoji_panel'),
      height: 150,
      decoration: const BoxDecoration(
        color: EmColors.background,
        border: Border(top: BorderSide(color: EmColors.line, width: 0.8)),
      ),
      child: GridView.builder(
        padding: const EdgeInsets.all(14),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 8,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        itemCount: _quickEmojis.length,
        itemBuilder: (context, index) {
          final emoji = _quickEmojis[index];
          return InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              final text = _inputController.text;
              _inputController.value = TextEditingValue(
                text: '$text$emoji',
                selection: TextSelection.collapsed(
                  offset: text.length + emoji.length,
                ),
              );
            },
            child: Center(
              child: Text(emoji, style: const TextStyle(fontSize: 24)),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = _kit.config.primaryColor;

    // 订阅用户资料变更流，确保资料异步补齐或修改个人资料后聊天页标题与气泡头像/昵称实时刷新
    return StreamBuilder<Map<String, User>>(
      stream: _kit.dataLayer.userStream,
      initialData: _kit.dataLayer.users,
      builder: (context, userSnapshot) {
        final usersMap = userSnapshot.data ?? _kit.dataLayer.users;
        // 单聊优先使用最新缓存昵称作为标题（仅当未指定自定义非 ID 标题时自动更新）
        final peerUser = widget.conversationType == ConversationType.single
            ? usersMap[widget.conversationId]
            : null;
        final peerNick = peerUser?.nickname?.trim();
        final String headerTitle;
        if (peerNick != null &&
            peerNick.isNotEmpty &&
            (widget.title == null || widget.title == widget.conversationId)) {
          headerTitle = peerNick;
        } else {
          headerTitle = widget.title ?? widget.conversationId;
        }

        return Scaffold(
          backgroundColor: EmColors.background,
          resizeToAvoidBottomInset: true,
          appBar: AppBar(
            title: Text(headerTitle),
            actions: [
              IconButton(
                icon: const Icon(Icons.call_outlined),
                tooltip: '语音通话',
                onPressed: () =>
                    _kit.emitFeatureUnavailable(FeatureIds.callAudio),
              ),
              IconButton(
                key: const Key('em_chat_info_btn'),
                icon: const Icon(Icons.more_horiz),
                tooltip: '详情',
                onPressed: _openInfoPage,
              ),
            ],
          ),
          body: Column(
            children: [
              // 聊天页顶部横幅插槽
              _kit.renderSlot<String>(
                SlotIds.chatBanner,
                context,
                widget.conversationId,
                const SizedBox.shrink(),
              ),
              // 消息列表（点击空白处收起键盘与面板）
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _dismissKeyboardAndPanels,
                  child: StreamBuilder<List<Message>>(
                    stream: _kit.dataLayer.messageStream,
                    initialData: _kit.dataLayer.messages,
                    builder: (context, snapshot) {
                      final messages = snapshot.data ?? const <Message>[];
                      // 消息列表更新时自动检查并批量补齐缺失发送者（含己方）的头像与昵称
                      if (messages.isNotEmpty) {
                        _ensureProfilesForMessages(messages);
                      }
                      if (messages.isEmpty) {
                        return const Center(
                          child: Text(
                            '暂无消息，发送一条开始聊天吧',
                            style:
                                TextStyle(color: EmColors.muted, fontSize: 14),
                          ),
                        );
                      }
                      return ListView.builder(
                        controller: _scrollController,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final msg = messages[index];
                          // 居中时间分组条：首条消息或与上一条消息间隔 > 5 分钟（300000 ms）时显示
                          final showTimeDivider = index == 0 ||
                              (msg.timestamp - messages[index - 1].timestamp)
                                      .abs() >
                                  5 * 60 * 1000;
                          final timeLabel = showTimeDivider
                              ? formatEmChatGroupTimestamp(msg.timestamp)
                              : '';
                          final isSelf = msg.direction == MessageDirection.send;
                          final senderId = msg.from.isNotEmpty
                              ? msg.from
                              : (isSelf ? (_kit.currentUserId ?? '') : '');
                          final senderUser =
                              usersMap[senderId] ?? _kit.dataLayer.getUser(senderId);
                          final senderName = (senderUser?.nickname != null &&
                                  senderUser!.nickname!.isNotEmpty)
                              ? senderUser.nickname!
                              : senderId;

                      final isRichCard = msg.type == MessageType.location ||
                          msg.type == MessageType.userCard ||
                          msg.type == MessageType.image ||
                          msg.type == MessageType.video ||
                          msg.type == MessageType.file ||
                          msg.type == MessageType.combine;

                      // 设计稿微直角气泡圆角：己方右上角 4px，对方左上角 4px
                      final bubbleRadius = isSelf
                          ? const BorderRadius.only(
                              topLeft: Radius.circular(14),
                              topRight: Radius.circular(4),
                              bottomLeft: Radius.circular(14),
                              bottomRight: Radius.circular(14),
                            )
                          : const BorderRadius.only(
                              topLeft: Radius.circular(4),
                              topRight: Radius.circular(14),
                              bottomLeft: Radius.circular(14),
                              bottomRight: Radius.circular(14),
                            );

                      final bubble = GestureDetector(
                        key: Key('em_msg_${msg.messageId}'),
                        onLongPress: () => _showMessageMenu(context, msg),
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 260),
                          padding: isRichCard
                              ? EdgeInsets.zero
                              : const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 10,
                                ),
                          decoration: isRichCard
                              ? null
                              : BoxDecoration(
                                  color:
                                      isSelf ? primaryColor : EmColors.surface,
                                  borderRadius: bubbleRadius,
                                  border: isSelf
                                      ? null
                                      : Border.all(
                                          color: EmColors.line,
                                          width: 0.8,
                                        ),
                                ),
                          child: _buildMessageContent(context, msg),
                        ),
                      );

                      return ValueListenableBuilder<bool>(
                        valueListenable: _kit.dataLayer.multiSelectMode,
                        builder: (context, isMultiSelect, _) {
                          return ValueListenableBuilder<Set<String>>(
                            valueListenable: _kit.dataLayer.selectedMessageIds,
                            builder: (context, selectedIds, _) {
                              final checked =
                                  selectedIds.contains(msg.messageId);
                              return ValueListenableBuilder<String?>(
                                valueListenable:
                                    _kit.dataLayer.highlightedMessageId,
                                builder: (context, highlightedId, _) {
                                  final isHighlighted =
                                      highlightedId == msg.messageId;
                                  return GestureDetector(
                                    onTap: isMultiSelect
                                        ? () => _kit.dataLayer
                                            .toggleMessageSelection(
                                            msg.messageId,
                                          )
                                        : null,
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 240),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                      decoration: isHighlighted
                                          ? BoxDecoration(
                                              color: EmColors.brand
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            )
                                          : null,
                                      child: Column(
                                        crossAxisAlignment: isSelf
                                            ? CrossAxisAlignment.end
                                            : CrossAxisAlignment.start,
                                        children: [
                                          // 居中时间分组条（替代每条气泡下的重复时间戳）
                                          if (showTimeDivider &&
                                              timeLabel.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 4,
                                                bottom: 10,
                                              ),
                                              child: Center(
                                                child: Container(
                                                  key: Key(
                                                    'em_msg_time_${msg.messageId}',
                                                  ),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 10,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: EmColors.soft,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      10,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    timeLabel,
                                                    style: const TextStyle(
                                                      fontSize: 11.5,
                                                      color: EmColors.muted,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          _kit.renderSlot<Message>(
                                            SlotIds.messageBubbleTop,
                                            context,
                                            msg,
                                            const SizedBox.shrink(),
                                          ),
                                          Row(
                                            mainAxisAlignment: isSelf
                                                ? MainAxisAlignment.end
                                                : MainAxisAlignment.start,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              if (isMultiSelect)
                                                Checkbox(
                                                  key: Key(
                                                    'em_msg_check_${msg.messageId}',
                                                  ),
                                                  value: checked,
                                                  activeColor: EmColors.brand,
                                                  onChanged: (_) => _kit
                                                      .dataLayer
                                                      .toggleMessageSelection(
                                                    msg.messageId,
                                                  ),
                                                ),
                                              if (!isSelf) ...[
                                                EmAvatar(
                                                  name: senderName,
                                                  seed: msg.from,
                                                  avatarUrl:
                                                      senderUser?.avatarUrl,
                                                  size: 36,
                                                  borderRadius: 10,
                                                ),
                                                const SizedBox(width: 8),
                                              ],
                                              Flexible(
                                                child: Column(
                                                  crossAxisAlignment: isSelf
                                                      ? CrossAxisAlignment.end
                                                      : CrossAxisAlignment
                                                          .start,
                                                  children: [
                                                    if (!isSelf &&
                                                        widget.conversationType ==
                                                            ConversationType
                                                                .group)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(
                                                          left: 2,
                                                          bottom: 3,
                                                        ),
                                                        child: Text(
                                                          senderName,
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 11,
                                                            color:
                                                                EmColors.muted,
                                                          ),
                                                        ),
                                                      ),
                                                    Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .center,
                                                      children: [
                                                        if (isSelf)
                                                          _kit.renderSlot<
                                                              Message>(
                                                            SlotIds
                                                                .messageStatus,
                                                            context,
                                                            msg,
                                                            _buildStatusIndicator(
                                                              msg,
                                                            ),
                                                          ),
                                                        Flexible(child: bubble),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (isSelf) ...[
                                                const SizedBox(width: 8),
                                                EmAvatar(
                                                  name: senderName.isNotEmpty
                                                      ? senderName
                                                      : '我',
                                                  seed: msg.from.isNotEmpty
                                                      ? msg.from
                                                      : 'me',
                                                  avatarUrl:
                                                      senderUser?.avatarUrl,
                                                  size: 36,
                                                  borderRadius: 10,
                                                ),
                                              ],
                                            ],
                                          ),
                                          _kit.renderSlot<Message>(
                                            SlotIds.messageBubbleBottom,
                                            context,
                                            msg,
                                            const SizedBox.shrink(),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ),
          // 输入框上方插槽
          _kit.renderSlot<String>(
            SlotIds.composerTop,
            context,
            widget.conversationId,
            const SizedBox.shrink(),
          ),
          // 底部输入栏：多选模式下自动隐藏，交由 composer.bottom 插槽展示多选工具栏
          ValueListenableBuilder<bool>(
            valueListenable: _kit.dataLayer.multiSelectMode,
            builder: (context, isMultiSelect, child) {
              if (isMultiSelect) return const SizedBox.shrink();
              return child!;
            },
            child: Container(
              decoration: const BoxDecoration(
                color: EmColors.surface,
                border:
                    Border(top: BorderSide(color: EmColors.line, width: 0.8)),
              ),
              child: SafeArea(
                top: false,
                bottom: !_plusPanelOpen && !_emojiPanelOpen,
                child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  // 多行输入增高时，语音/表情/加号/发送按钮稳稳锚定底部对齐
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // 左侧语音/键盘切换按钮（统一 24px 图标尺寸与 40×40 底对齐热区）
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: IconButton(
                        key: const Key('em_chat_voice_toggle_btn'),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        iconSize: 24,
                        icon: Icon(
                          _voiceMode
                              ? Icons.keyboard_alt_outlined
                              : Icons.mic_none_rounded,
                          size: 24,
                          color: EmColors.ink,
                        ),
                        tooltip: _voiceMode ? '切换键盘' : '语音输入',
                        onPressed: () {
                          setState(() {
                            _voiceMode = !_voiceMode;
                            if (_voiceMode) {
                              _plusPanelOpen = false;
                              _emojiPanelOpen = false;
                              FocusScope.of(context).unfocus();
                            }
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 4),
                    // 中间输入区：文本输入框 或 按住说话语音条
                    Expanded(
                      child: _voiceMode
                          ? GestureDetector(
                              key: const Key('em_chat_voice_hold_bar'),
                              onTap: () {
                                _kit.emitFeedback('info', '长按可录制语音消息');
                              },
                              onLongPressEnd: (_) async {
                                // 传入合法的 VoiceRecordInput（默认最长录制 60 秒），避免 null 强转触发 TypeError
                                final out = await _kit.run(
                                  Ops.voiceRecord,
                                  const VoiceRecordInput(maxDurationMs: 60000),
                                );
                                if (out.file.localPath.isEmpty) return;
                                final now =
                                    DateTime.now().millisecondsSinceEpoch;
                                await _kit.run(
                                  Ops.messageSend,
                                  MessageSendInput(
                                    message: Message(
                                      messageId: 'local-$now',
                                      localId: 'local-$now',
                                      conversationId: widget.conversationId,
                                      conversationType: widget.conversationType,
                                      from: _kit.currentUserId ?? '',
                                      to: widget.conversationId,
                                      type: MessageType.voice,
                                      attachment: Attachment(
                                        localPath: out.file.localPath,
                                        fileName: out.file.fileName,
                                        sizeBytes: out.file.sizeBytes,
                                        durationMs: out.file.durationMs,
                                      ),
                                      timestamp: now,
                                      localTimestamp: now,
                                      status: MessageStatus.sending,
                                      direction: MessageDirection.send,
                                      ext: const {},
                                    ),
                                  ),
                                );
                                _scrollToBottom();
                              },
                              child: Container(
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: EmColors.soft,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  '按住 说话',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: EmColors.ink,
                                  ),
                                ),
                              ),
                            )
                          : TextField(
                              key: const Key('em_chat_input'),
                              controller: _inputController,
                              focusNode: _inputFocusNode,
                              minLines: 1,
                              maxLines: 4,
                              textInputAction: TextInputAction.send,
                              style: const TextStyle(
                                fontSize: 15,
                                color: EmColors.ink,
                              ),
                              decoration: InputDecoration(
                                hintText: '输入消息...',
                                hintStyle: const TextStyle(
                                  color: EmColors.muted,
                                  fontSize: 14,
                                ),
                                isDense: true,
                                filled: true,
                                fillColor: EmColors.soft,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide.none,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                              onSubmitted: (_) => _sendText(),
                            ),
                    ),
                    const SizedBox(width: 4),
                    // 右侧表情按钮（统一 24px 图标尺寸与 40×40 底对齐热区）
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: IconButton(
                        key: const Key('em_chat_emoji_btn'),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        iconSize: 24,
                        icon: Icon(
                          _emojiPanelOpen
                              ? Icons.keyboard_alt_outlined
                              : Icons.sentiment_satisfied_outlined,
                          size: 24,
                          color: EmColors.ink,
                        ),
                        tooltip: '表情',
                        onPressed: () {
                          FocusScope.of(context).unfocus();
                          setState(() {
                            _voiceMode = false;
                            _plusPanelOpen = false;
                            _emojiPanelOpen = !_emojiPanelOpen;
                          });
                        },
                      ),
                    ),
                    // 最右侧：有输入内容时显示翡翠绿「发送」按钮，为空时显示「+」按钮（均底部对齐）
                    if (_hasInputText && !_voiceMode)
                      Padding(
                        padding: const EdgeInsets.only(left: 2, bottom: 2),
                        child: SizedBox(
                          height: 36,
                          child: ElevatedButton(
                            key: const Key('em_chat_send_btn'),
                            onPressed: _sendText,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text(
                              '发送',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: IconButton(
                          key: const Key('em_chat_plus_btn'),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          iconSize: 24,
                          icon: Icon(
                            _plusPanelOpen
                                ? Icons.keyboard_alt_outlined
                                : Icons.add_circle_outline,
                            size: 24,
                            color: EmColors.ink,
                          ),
                          tooltip: '更多功能',
                          onPressed: () {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              _voiceMode = false;
                              _emojiPanelOpen = false;
                              _plusPanelOpen = !_plusPanelOpen;
                            });
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            ),
          ),
          // 输入框下方插槽
          _kit.renderSlot<String>(
            SlotIds.composerBottom,
            context,
            widget.conversationId,
            const SizedBox.shrink(),
          ),
          // 快捷表情面板
          if (_emojiPanelOpen) SafeArea(top: false, child: _buildEmojiPanel()),
          // 4×2 白底图标卡片加号分页网格面板
          if (_plusPanelOpen)
            SafeArea(
              top: false,
              child: EmComposerPlusGrid(
                actions: _buildPlusActions(context),
                columns: _kit.config.composerPlusColumns,
                rows: _kit.config.composerPlusRows,
              ),
            ),
        ],
      ),
    );
      },
    );
  }
}
