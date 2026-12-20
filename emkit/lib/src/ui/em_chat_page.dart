import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter/services.dart';

import '../core/em_action.dart';
import '../core/em_kit.dart';
import '../generated/catalog.dart';
import 'em_composer_plus_grid.dart';
import 'em_contact_pages.dart';
import 'em_group_pages.dart';

/// 聊天页（PageIds.chat），支持单聊与群聊。
/// 内置全部一期消息气泡渲染、插槽扩展点、长按菜单（一期 + 后续期入口）、加号分页网格。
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
  final ScrollController _scrollController = ScrollController();

  // 是否展开底部加号分页网格
  bool _plusPanelOpen = false;

  @override
  void initState() {
    super.initState();
    // 激活当前会话的消息窗口并加载历史消息 + 清除未读数
    _kit.dataLayer.activateMessageWindow(
      widget.conversationId,
      widget.conversationType,
    );
    unawaited(_initChat());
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
  }

  @override
  void dispose() {
    _kit.dataLayer.closeMessageWindow();
    _inputController.dispose();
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
  }

  /// 构建加号面板默认动作（保留一期与后续期全部 9 个入口）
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

  /// 构建消息长按默认菜单（一期支持复制/撤回/删除，后续期保留入口并派发 feature.unavailable）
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
          icon: Icons.copy,
          perform: () async {
            await Clipboard.setData(ClipboardData(text: msg.text!));
            _kit.emitFeedback('info', 'message.copied');
          },
        ),
      if (isSelf)
        EmAction(
          id: MessageLongPressActions.recall,
          label: '撤回',
          icon: Icons.undo,
          perform: () async {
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
      // 后续期入口：点击派发 feature.unavailable 事件交由宿主提示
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
        id: MessageLongPressActions.translate,
        label: '翻译',
        icon: Icons.translate,
        perform: () async =>
            _kit.emitFeatureUnavailable(FeatureIds.messageTranslate),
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
    ];

    return _kit.resolveActions<Message>(
      ActionListIds.messageLongPress,
      context,
      msg,
      defaults,
    );
  }

  /// 展示消息长按菜单（支持底部面板与气泡菜单两种内置呈现样式）
  void _showMessageMenu(BuildContext context, Message msg) {
    final actions = _buildMessageLongPressActions(context, msg);
    if (actions.isEmpty) return;

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Wrap(
          children: actions
              .map(
                (action) => ListTile(
                  key: Key('em_msg_action_${action.id}'),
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
        color: isSelf ? Colors.white : Colors.black87,
        fontSize: 15,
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
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      case MessageStatus.failed:
        return IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          icon: const Icon(Icons.error, color: Colors.red, size: 18),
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

  @override
  Widget build(BuildContext context) {
    final headerTitle = widget.title ?? widget.conversationId;

    return Scaffold(
      appBar: AppBar(
        title: Text(headerTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.call_outlined),
            tooltip: '语音通话',
            onPressed: () => _kit.emitFeatureUnavailable(FeatureIds.callAudio),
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
          // 消息列表
          Expanded(
            child: StreamBuilder<List<Message>>(
              stream: _kit.dataLayer.messageStream,
              initialData: _kit.dataLayer.messages,
              builder: (context, snapshot) {
                final messages = snapshot.data ?? const [];
                if (messages.isEmpty) {
                  return const Center(
                    child: Text('暂无消息，发送一条开始聊天吧', style: TextStyle(color: Colors.grey)),
                  );
                }
                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    final isSelf = msg.direction == MessageDirection.send;
                    final bubbleColor = isSelf
                        ? _kit.config.primaryColor
                        : Colors.grey.shade200;

                    final isRichCard = msg.type == MessageType.location ||
                        msg.type == MessageType.userCard ||
                        msg.type == MessageType.image ||
                        msg.type == MessageType.file;

                    final bubble = GestureDetector(
                      key: Key('em_msg_${msg.messageId}'),
                      onLongPress: () => _showMessageMenu(context, msg),
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 260),
                        padding: isRichCard
                            ? EdgeInsets.zero
                            : const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                        decoration: isRichCard
                            ? null
                            : BoxDecoration(
                                color: bubbleColor,
                                borderRadius: BorderRadius.circular(12),
                              ),
                        child: _buildMessageContent(context, msg),
                      ),
                    );

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: isSelf
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: [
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
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (!isSelf) ...[
                                CircleAvatar(
                                  radius: 16,
                                  child: Text(
                                    msg.from.isNotEmpty
                                        ? msg.from[0].toUpperCase()
                                        : '?',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (isSelf)
                                _kit.renderSlot<Message>(
                                  SlotIds.messageStatus,
                                  context,
                                  msg,
                                  _buildStatusIndicator(msg),
                                ),
                              bubble,
                              if (isSelf) ...[
                                const SizedBox(width: 8),
                                CircleAvatar(
                                  radius: 16,
                                  child: Text(
                                    (msg.from.isNotEmpty ? msg.from[0] : 'M')
                                        .toUpperCase(),
                                    style: const TextStyle(fontSize: 12),
                                  ),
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
                    );
                  },
                );
              },
            ),
          ),
          // 输入框上方插槽
          _kit.renderSlot<String>(
            SlotIds.composerTop,
            context,
            widget.conversationId,
            const SizedBox.shrink(),
          ),
          // 底部输入栏
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.grey.shade300)),
              ),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('em_chat_plus_btn'),
                    icon: Icon(_plusPanelOpen ? Icons.keyboard : Icons.add_circle_outline),
                    onPressed: () {
                      setState(() => _plusPanelOpen = !_plusPanelOpen);
                    },
                  ),
                  Expanded(
                    child: TextField(
                      key: const Key('em_chat_input'),
                      controller: _inputController,
                      decoration: const InputDecoration(
                        hintText: '输入消息...',
                        isDense: true,
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                      onSubmitted: (_) => _sendText(),
                    ),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton(
                    key: const Key('em_chat_send_btn'),
                    onPressed: _sendText,
                    child: const Text('发送'),
                  ),
                ],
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
          // 加号分页网格面板
          if (_plusPanelOpen)
            EmComposerPlusGrid(
              actions: _buildPlusActions(context),
              columns: _kit.config.composerPlusColumns,
              rows: _kit.config.composerPlusRows,
            ),
        ],
      ),
    );
  }
}
