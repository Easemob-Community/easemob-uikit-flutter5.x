// emkit 真实 SDK 数据层（dart/Flutter）
// 使用 im_flutter_sdk ^5.1.0（catalog version 0.1.0 生成的类型）
// 只做内存视图：从 ChatClient/ChatConversation/ChatMessage 映射到 kit 实体，
// 不重复持久化 SDK 已持久化的数据。

import 'dart:async';
import 'package:im_flutter_sdk/im_flutter_sdk.dart';

import 'catalog/models.dart';

/// 把 SDK ChatMessage 转成 kit Message（发送状态由调用者指定）
Message chatMsgToMessage(ChatMessage m, {MessageSendStatus? statusOverride}) {
  final isSelf = m.direction == MessageDirection.SEND;
  MessageBodyType bt;
  switch (m.body.type) {
    case MessageType.TXT:
      bt = MessageBodyType.text;
      break;
    case MessageType.IMAGE:
      bt = MessageBodyType.image;
      break;
    case MessageType.VOICE:
      bt = MessageBodyType.voice;
      break;
    case MessageType.VIDEO:
      bt = MessageBodyType.video;
      break;
    case MessageType.FILE:
      bt = MessageBodyType.file;
      break;
    case MessageType.LOCATION:
      bt = MessageBodyType.location;
      break;
    default:
      bt = MessageBodyType.custom;
  }

  MessageSendStatus ss;
  if (statusOverride != null) {
    ss = statusOverride;
  } else if (isSelf) {
    switch (m.status) {
      case MessageStatus.CREATE:
      case MessageStatus.PROGRESS:
        ss = MessageSendStatus.sending;
        break;
      case MessageStatus.SUCCESS:
        ss = MessageSendStatus.sent;
        break;
      case MessageStatus.FAIL:
        ss = MessageSendStatus.failed;
        break;
    }
  } else {
    ss = MessageSendStatus.sent;
  }

  String? textContent;
  if (m.body is ChatTextMessageBody) {
    textContent = (m.body as ChatTextMessageBody).content;
  }

  // msgId: 本地消息在发送成功前，_msgId 为 null，getter 返回 _msgLocalId；
  // 发送成功后 SDK 不写回 _msgId 到原对象（见 sendMessage 源码），
  // 需通过 ChatMessageEvent.onSuccess 拿到带服务端 id 的 ChatMessage。
  return Message(
    messageId: m.msgId,
    localId: m.msgId, // 外部传入时 msgId 已是正确 id（本地 or 服务端）
    conversationId: m.conversationId ?? m.to ?? '',
    from: m.from ?? '',
    to: m.to ?? '',
    bodyType: bt,
    text: textContent,
    serverTime: m.serverTime,
    localTime: m.localTime,
    isSelf: isSelf,
    sendStatus: ss,
    ext: m.attributes,
  );
}

/// 把 SDK ChatConversation 转成 kit Conversation（异步：需要读未读数和最后一条消息）
Future<Conversation> chatConvToConversation(ChatConversation conv) async {
  final unread = await conv.unreadCount();
  final lastMsg = await conv.latestMessage();
  final type =
      conv.type == ChatConversationType.Chat ? 'single' : 'group';

  Message? last;
  if (lastMsg != null) {
    last = chatMsgToMessage(lastMsg);
  }

  return Conversation(
    conversationId: conv.id,
    type: type,
    unreadCount: unread,
    lastMessage: last,
    isPinned: conv.isPinned,
  );
}

/// kit 数据层：会话列表 + 活跃消息窗口
/// 只在主 Isolate（Dart event loop）上写入，不加锁。
class DataLayer {
  DataLayer();

  // ---- 会话列表 ----
  final List<Conversation> _convList = [];
  List<Conversation> get conversationList => List.unmodifiable(_convList);

  final _convController = StreamController<List<Conversation>>.broadcast();
  Stream<List<Conversation>> get conversationStream => _convController.stream;

  // ---- 活跃消息窗口（一次只有一个会话的窗口） ----
  String? _activeConvId;
  // 消息表：key 为消息 id（优先服务端 id），value 为 Message
  // 本地 id -> message（发送中）和 serverId -> message（发送后）均独立存储，
  // 发送成功后从 localId key 迁移到 serverId key。
  final Map<String, Message> _msgById = {}; // id -> Message
  final Map<String, String> _localToServer = {}; // localId -> serverId

  List<Message> get messageWindow {
    // 按服务端时间升序，sending 排在末尾
    final msgs = _msgById.values.toList();
    msgs.sort((a, b) {
      if (a.sendStatus == MessageSendStatus.sending &&
          b.sendStatus != MessageSendStatus.sending) return 1;
      if (a.sendStatus != MessageSendStatus.sending &&
          b.sendStatus == MessageSendStatus.sending) return -1;
      final cmp = a.serverTime.compareTo(b.serverTime);
      if (cmp != 0) return cmp;
      return a.messageId.compareTo(b.messageId);
    });
    return List.unmodifiable(msgs);
  }

  final _msgController = StreamController<List<Message>>.broadcast();
  Stream<List<Message>> get messageStream => _msgController.stream;

  // ---- 写入方法 ----

  /// 更新会话列表
  void setConversations(List<Conversation> convs) {
    _convList
      ..clear()
      ..addAll(convs);
    _convController.add(List.unmodifiable(_convList));
  }

  /// 以 conversationId 和 unreadCount 更新单条会话（upsert）
  void upsertConversation(Conversation conv) {
    final idx = _convList.indexWhere((c) => c.conversationId == conv.conversationId);
    if (idx >= 0) {
      _convList[idx] = conv;
    } else {
      _convList.add(conv);
    }
    _convController.add(List.unmodifiable(_convList));
  }

  /// 打开某会话的消息窗口，加载 SDK 本地消息
  Future<void> openMessageWindow(
    String conversationId,
    String convType, {
    int limit = 20,
  }) async {
    _activeConvId = conversationId;
    _msgById.clear();
    _localToServer.clear();

    final conv = await ChatClient.getInstance.chatManager.getConversation(
      conversationId,
      type: convType == 'single'
          ? ChatConversationType.Chat
          : ChatConversationType.GroupChat,
    );
    if (conv == null) {
      _notifyMsgs();
      return;
    }
    final msgs = await conv.loadMessages(loadCount: limit);
    for (final m in msgs) {
      _upsertSdkMessage(m);
    }
    _notifyMsgs();
  }

  /// 关闭消息窗口，清空内存视图
  void closeMessageWindow() {
    _activeConvId = null;
    _msgById.clear();
    _localToServer.clear();
    _notifyMsgs();
  }

  /// 追加历史消息（loadHistory 分页）
  void prependMessages(List<ChatMessage> sdkMsgs) {
    for (final m in sdkMsgs) {
      _upsertSdkMessage(m);
    }
    _notifyMsgs();
  }

  /// 追加新收到的消息（online receive callback）
  void appendMessage(ChatMessage sdkMsg) {
    _upsertSdkMessage(sdkMsg);
    _notifyMsgs();
  }

  /// 插入本地 sending 消息（message.send 开始时调用）
  /// 返回本地 id。
  String insertSendingMessage(ChatMessage sdkMsg) {
    final localId = sdkMsg.msgId; // 此时 _msgId 为 null，getter 返回 _msgLocalId
    final m = chatMsgToMessage(sdkMsg, statusOverride: MessageSendStatus.sending);
    _msgById[localId] = m;
    _notifyMsgs();
    return localId;
  }

  /// 发送成功后，用服务端 id 替换本地 id（onSuccess 回调中调用）
  /// prevLocalId: ChatMessageEvent.onSuccess 传入的 localId（原始本地 id）
  /// serverMsg: onSuccess 传入的带服务端 id 的 ChatMessage
  void onMessageSendSuccess(String prevLocalId, ChatMessage serverMsg) {
    final serverId = serverMsg.msgId;
    // 移除本地 id 条目
    final existing = _msgById.remove(prevLocalId);
    if (existing != null) {
      // 以服务端 id 存入，更新状态
      final updated = chatMsgToMessage(serverMsg, statusOverride: MessageSendStatus.sent);
      _msgById[serverId] = updated;
      _localToServer[prevLocalId] = serverId;
    }
    _notifyMsgs();
  }

  /// 发送失败
  void onMessageSendFailed(String prevLocalId, ChatMessage failedMsg) {
    final existing = _msgById[prevLocalId];
    if (existing != null) {
      _msgById[prevLocalId] = existing.copyWith(sendStatus: MessageSendStatus.failed);
    }
    _notifyMsgs();
  }

  /// 重连后对账：重新加载消息窗口
  Future<void> reconcileIfOpen() async {
    if (_activeConvId == null) return;
    final conv = await ChatClient.getInstance.chatManager.getConversation(
      _activeConvId!,
      type: ChatConversationType.Chat,
      createIfNeed: false,
    );
    if (conv == null) return;
    final newMsgs = await conv.loadMessages(loadCount: 20);
    for (final m in newMsgs) {
      _upsertSdkMessage(m);
    }
    _notifyMsgs();
  }

  void _upsertSdkMessage(ChatMessage sdkMsg) {
    final id = sdkMsg.msgId;
    // 若已存在映射（本地 id -> 服务端 id），则跳过（避免重复）
    if (_localToServer.containsKey(id)) return;
    // 幂等写入：按 msgId upsert
    _msgById[id] = chatMsgToMessage(sdkMsg);
  }

  void _notifyMsgs() {
    _msgController.add(messageWindow);
  }

  /// 清空所有内存数据（logout 时调用）
  void clear() {
    _convList.clear();
    _msgById.clear();
    _localToServer.clear();
    _activeConvId = null;
    _convController.add([]);
    _msgController.add([]);
  }

  void dispose() {
    _convController.close();
    _msgController.close();
  }
}
