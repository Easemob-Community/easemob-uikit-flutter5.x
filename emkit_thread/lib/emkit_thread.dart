/// emkit_thread - 环信 UIKit 5.x Flutter 群话题独立插件（plugin.thread）
library;

import 'dart:async';

import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;

/// 群话题独立插件（id: `plugin.thread`）。
/// 提供群消息话题入口条、群详情「群话题」入口、[EmThreadListPage] 与 [EmThreadChatPage]。
class EmThreadPlugin extends EmKitPlugin {
  final EmKit _kit;

  EmThreadPlugin({EmKit? kit}) : _kit = kit ?? EmKit.instance;

  @override
  String get id => 'plugin.thread';

  @override
  String get version => '0.3.0';

  @override
  void install(EmPluginApi api) {
    // 声明所需核心 Op，setup 阶段自动校验
    api.declareRequiredOp(Ops.threadCreate.name);
    api.declareRequiredOp(Ops.threadLoadList.name);
    api.declareRequiredOp(Ops.threadFetchDetail.name);
    api.declareRequiredOp(Ops.threadUpdateName.name);
    api.declareRequiredOp(Ops.threadLeave.name);
    api.declareRequiredOp(Ops.threadDestroy.name);

    // 1. 注册话题列表页与话题聊天页工厂
    api.registerPage(
      PageIds.threadList,
      (String groupId) => EmThreadListPage(groupId: groupId),
    );
    api.registerPage(
      PageIds.threadChat,
      (String groupId, String threadId, {String? threadName}) =>
          EmThreadChatPage(
        groupId: groupId,
        threadId: threadId,
        threadName: threadName,
      ),
    );

    // 2. 接管群消息长按菜单「话题」动作
    api.registerActionsFilter<Message>(
      ActionListIds.messageLongPress,
      (context, message, defaults) {
        if (message.conversationType != ConversationType.group) {
          return defaults;
        }
        final next = List<EmAction>.from(defaults);
        final existingThread = message.threadInfo ??
            _kit.dataLayer.getThreadForMessage(message.messageId);
        final threadAction = EmAction(
          id: MessageLongPressActions.thread,
          label: existingThread != null ? '查看话题' : '创建话题',
          icon: Icons.forum_outlined,
          perform: () async {
            if (existingThread != null) {
              await _pushPage(
                EmThreadChatPage(
                  groupId: message.conversationId,
                  threadId: existingThread.threadId,
                  threadName: existingThread.threadName,
                ),
                fallbackContext: context,
              );
              return;
            }
            final uiCtx = _resolveContext(context);
            if (uiCtx == null || !uiCtx.mounted) return;
            final name = await _showCreateThreadDialog(uiCtx);
            if (name == null || name.trim().isEmpty) return;
            try {
              final out = await _kit.run(
                Ops.threadCreate,
                ThreadCreateInput(
                  groupId: message.conversationId,
                  messageId: message.messageId,
                  name: name.trim(),
                ),
              );
              await _pushPage(
                EmThreadChatPage(
                  groupId: message.conversationId,
                  threadId: out.thread.threadId,
                  threadName: out.thread.threadName,
                ),
                fallbackContext: context.mounted ? context : null,
              );
            } catch (e) {
              _kit.emitFeedback('error', '创建话题失败：$e');
            }
          },
        );
        final idx =
            next.indexWhere((a) => a.id == MessageLongPressActions.thread);
        if (idx >= 0) {
          next[idx] = threadAction;
        } else {
          next.add(threadAction);
        }
        return next;
      },
    );

    // 3. 注册气泡下方插槽：群消息若已关联话题，渲染话题入口条
    api.registerSlot<Message>(
      SlotIds.messageBubbleBottom,
      (context, message, _) {
        if (message.conversationType != ConversationType.group) return null;
        final info = message.threadInfo ??
            _kit.dataLayer.getThreadForMessage(message.messageId);
        if (info == null) return null;
        final isSelf = message.direction == MessageDirection.send;
        return Padding(
          padding: EdgeInsets.only(
            top: 4,
            left: isSelf ? 0 : 44,
            right: isSelf ? 44 : 0,
          ),
          child: Align(
            alignment: isSelf ? Alignment.centerRight : Alignment.centerLeft,
            child: InkWell(
              key: Key('em_thread_entry_${info.threadId}'),
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                _kit.intents.emit(
                  Intents.messageThreadTap,
                  MessageThreadTapPayload(
                    groupId: info.parentId,
                    threadId: info.threadId,
                    messageId: message.messageId,
                  ),
                );
              },
              child: Container(
                constraints: const BoxConstraints(maxWidth: 240),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: EmColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: EmColors.line, width: 0.8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.forum_outlined,
                      size: 14,
                      color: EmColors.brand,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        info.threadName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: EmColors.brand,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${info.messageCount} 条回复',
                      style: const TextStyle(
                        fontSize: 11,
                        color: EmColors.muted,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 14,
                      color: EmColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    // 4. 绑定意图：点击消息话题入口条 -> 进入话题聊天页
    api.bindIntent(
      Intents.messageThreadTap,
      (MessageThreadTapPayload payload) {
        final info = _kit.dataLayer.getThread(payload.threadId);
        unawaited(
          _pushPage(
            EmThreadChatPage(
              groupId: payload.groupId,
              threadId: payload.threadId,
              threadName: info?.threadName,
            ),
          ),
        );
      },
    );

    // 5. 绑定意图：点击群详情「群话题」入口 -> 进入群话题列表页
    api.bindIntent(
      Intents.groupDetailThreadsTap,
      (GroupDetailThreadsTapPayload payload) {
        unawaited(_pushPage(EmThreadListPage(groupId: payload.groupId)));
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

  /// 推入目标页面
  Future<void> _pushPage(Widget page, {BuildContext? fallbackContext}) async {
    final adapter = _kit.navAdapter;
    if (adapter is FlutterNavAdapter &&
        adapter.navigatorKey.currentState != null) {
      await adapter.navigatorKey.currentState!.push<void>(
        MaterialPageRoute<void>(builder: (_) => page),
      );
      return;
    }
    if (fallbackContext != null && fallbackContext.mounted) {
      await Navigator.of(fallbackContext).push<void>(
        MaterialPageRoute<void>(builder: (_) => page),
      );
    }
  }

  /// 弹出创建话题名称输入框
  Future<String?> _showCreateThreadDialog(BuildContext context) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('创建群话题'),
        content: TextField(
          key: const Key('em_thread_name_input'),
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '输入话题名称',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('取消'),
          ),
          ElevatedButton(
            key: const Key('em_thread_create_confirm_btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(controller.text),
            style: ElevatedButton.styleFrom(
              backgroundColor: EmColors.brand,
              foregroundColor: Colors.white,
            ),
            child: const Text('创建'),
          ),
        ],
      ),
    );
  }
}

/// 群话题列表页（PageIds.threadList）。
class EmThreadListPage extends StatefulWidget {
  /// 所属群组 ID
  final String groupId;

  const EmThreadListPage({super.key, required this.groupId});

  @override
  State<EmThreadListPage> createState() => _EmThreadListPageState();
}

class _EmThreadListPageState extends State<EmThreadListPage> {
  final EmKit _kit = EmKit.instance;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadThreads());
  }

  /// 拉取群话题列表
  Future<void> _loadThreads() async {
    try {
      await _kit.run(
        Ops.threadLoadList,
        ThreadLoadListInput(groupId: widget.groupId, limit: 20),
      );
    } catch (_) {
      // 网络失败时继续展示内存缓存
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(title: const Text('群话题')),
      body: StreamBuilder<List<ChatThreadInfo>>(
        stream: _kit.dataLayer.threadStream,
        initialData: _kit.dataLayer.getThreadsForGroup(widget.groupId),
        builder: (context, snapshot) {
          final items = _kit.dataLayer.getThreadsForGroup(widget.groupId);
          if (_loading && items.isEmpty) {
            return const Center(
              child: CircularProgressIndicator(color: EmColors.brand),
            );
          }
          if (items.isEmpty) {
            return const Center(
              child: Text(
                '暂无群话题，长按群消息可创建话题',
                style: TextStyle(color: EmColors.muted, fontSize: 14),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final thread = items[index];
              return Container(
                key: Key('em_thread_item_${thread.threadId}'),
                decoration: BoxDecoration(
                  color: EmColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: EmColors.line),
                ),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: EmColors.brandSoft,
                    child: Icon(
                      Icons.forum_outlined,
                      color: EmColors.brand,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    thread.threadName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: EmColors.ink,
                    ),
                  ),
                  subtitle: Text(
                    thread.lastMessagePreview?.isNotEmpty == true
                        ? thread.lastMessagePreview!
                        : '${thread.messageCount} 条回复 · ${thread.memberCount} 人参与',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: EmColors.muted,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: EmColors.muted,
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EmThreadChatPage(
                          groupId: widget.groupId,
                          threadId: thread.threadId,
                          threadName: thread.threadName,
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// 群话题聊天页（PageIds.threadChat）。
/// 支持查看话题详情、修改话题名称、退出/解散话题以及在话题内发送文本消息。
class EmThreadChatPage extends StatefulWidget {
  /// 所属群组 ID
  final String groupId;

  /// 话题 ID
  final String threadId;

  /// 初始话题名称
  final String? threadName;

  const EmThreadChatPage({
    super.key,
    required this.groupId,
    required this.threadId,
    this.threadName,
  });

  @override
  State<EmThreadChatPage> createState() => _EmThreadChatPageState();
}

class _EmThreadChatPageState extends State<EmThreadChatPage> {
  final EmKit _kit = EmKit.instance;
  final TextEditingController _inputController = TextEditingController();
  final List<Message> _messages = <Message>[];
  String _title = '';

  @override
  void initState() {
    super.initState();
    _title = widget.threadName ??
        _kit.dataLayer.getThread(widget.threadId)?.threadName ??
        '群话题';
    unawaited(_loadThreadDetail());
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  /// 拉取话题最新详情
  Future<void> _loadThreadDetail() async {
    try {
      final out = await _kit.run(
        Ops.threadFetchDetail,
        ThreadFetchDetailInput(threadId: widget.threadId),
      );
      if (mounted) {
        setState(() => _title = out.thread.threadName);
      }
    } catch (_) {}
  }

  /// 发送话题内文本消息
  Future<void> _sendMessage() async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    _inputController.clear();
    final now = DateTime.now().millisecondsSinceEpoch;
    final localId = 'local-thread-$now';
    final msg = Message(
      messageId: localId,
      localId: localId,
      conversationId: widget.threadId,
      conversationType: ConversationType.group,
      from: _kit.currentUserId ?? '',
      to: widget.threadId,
      type: MessageType.text,
      text: text,
      timestamp: now,
      localTimestamp: now,
      status: MessageStatus.sending,
      direction: MessageDirection.send,
      ext: const <String, String>{'em_is_thread': 'true'},
    );
    try {
      final out = await _kit.run(
        Ops.messageSend,
        MessageSendInput(message: msg),
      );
      if (mounted) {
        setState(() => _messages.add(out.message));
      }
    } catch (e) {
      _kit.emitFeedback('error', '发送话题消息失败：$e');
    }
  }

  /// 修改话题名称
  Future<void> _renameThread() async {
    final controller = TextEditingController(text: _title);
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('修改话题名称'),
        content: TextField(
          key: const Key('em_thread_rename_input'),
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('取消'),
          ),
          ElevatedButton(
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
    if (newName == null || newName.trim().isEmpty) return;
    try {
      await _kit.run(
        Ops.threadUpdateName,
        ThreadUpdateNameInput(
          threadId: widget.threadId,
          name: newName.trim(),
        ),
      );
      if (mounted) setState(() => _title = newName.trim());
      _kit.emitFeedback('info', '话题名称已更新');
    } catch (e) {
      _kit.emitFeedback('error', '修改话题名称失败：$e');
    }
  }

  /// 退出或解散话题
  Future<void> _handleThreadMenu(String action) async {
    try {
      if (action == 'rename') {
        await _renameThread();
      } else if (action == 'leave') {
        await _kit.run(
          Ops.threadLeave,
          ThreadLeaveInput(threadId: widget.threadId),
        );
        if (mounted) Navigator.of(context).pop();
      } else if (action == 'destroy') {
        await _kit.run(
          Ops.threadDestroy,
          ThreadDestroyInput(threadId: widget.threadId),
        );
        if (mounted) Navigator.of(context).pop();
      }
    } catch (e) {
      _kit.emitFeedback('error', '操作失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(
        title: Text(_title),
        actions: [
          PopupMenuButton<String>(
            key: const Key('em_thread_menu_btn'),
            onSelected: _handleThreadMenu,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('修改名称')),
              PopupMenuItem(value: 'leave', child: Text('退出话题')),
              PopupMenuItem(
                value: 'destroy',
                child: Text('解散话题', style: TextStyle(color: EmColors.badge)),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? const Center(
                    child: Text(
                      '在话题中发送第一条回复吧',
                      style: TextStyle(color: EmColors.muted, fontSize: 14),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _messages.length,
                    itemBuilder: (_, index) {
                      final msg = _messages[index];
                      final isSelf = msg.direction == MessageDirection.send;
                      return Align(
                        alignment: isSelf
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: isSelf ? EmColors.brand : EmColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: isSelf
                                ? null
                                : Border.all(color: EmColors.line),
                          ),
                          child: Text(
                            msg.text ?? formatMessagePreview(msg),
                            style: TextStyle(
                              fontSize: 14,
                              color: isSelf ? Colors.white : EmColors.ink,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Container(
            color: EmColors.surface,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('em_thread_chat_input'),
                      controller: _inputController,
                      decoration: InputDecoration(
                        hintText: '回复话题...',
                        isDense: true,
                        filled: true,
                        fillColor: EmColors.soft,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    key: const Key('em_thread_chat_send_btn'),
                    onPressed: _sendMessage,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: EmColors.brand,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('发送'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
