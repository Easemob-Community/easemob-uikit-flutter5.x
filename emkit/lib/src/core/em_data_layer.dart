import 'dart:async';

import 'package:im_flutter_sdk/im_flutter_sdk.dart' as em;

import '../generated/catalog.dart';
import 'em_action.dart';

/// 将环信 SDK 的 ChatConversationType 转为 catalog ConversationType。
ConversationType sdkConvTypeToCatalog(em.ChatConversationType type) {
  return type == em.ChatConversationType.GroupChat
      ? ConversationType.group
      : ConversationType.single;
}

/// 将 catalog ConversationType 转为环信 SDK 的 ChatConversationType。
em.ChatConversationType catalogConvTypeToSdk(ConversationType type) {
  return type == ConversationType.group
      ? em.ChatConversationType.GroupChat
      : em.ChatConversationType.Chat;
}

/// 将 catalog ConversationType 转为环信 SDK 的 ChatType。
em.ChatType catalogConvTypeToChatType(ConversationType type) {
  return type == ConversationType.group ? em.ChatType.GroupChat : em.ChatType.Chat;
}

/// 将环信 SDK 的 ChatMessage 映射为 catalog Message。
Message sdkMessageToCatalog(
  em.ChatMessage sdkMsg, {
  MessageStatus? statusOverride,
  String? localIdOverride,
}) {
  // 判断消息方向
  final isSend = sdkMsg.direction == em.MessageDirection.SEND;
  final direction = isSend ? MessageDirection.send : MessageDirection.receive;

  // 判断会话类型
  final convType = sdkMsg.chatType == em.ChatType.GroupChat
      ? ConversationType.group
      : ConversationType.single;

  // 解析消息体类型、文本、附件、位置、名片
  MessageType msgType = MessageType.text;
  String? text;
  Attachment? attachment;
  Location? location;
  UserCard? card;

  final body = sdkMsg.body;
  if (body is em.ChatTextMessageBody) {
    msgType = MessageType.text;
    text = body.content;
  } else if (body is em.ChatImageMessageBody) {
    msgType = MessageType.image;
    attachment = Attachment(
      remoteUrl: body.remotePath,
      localPath: body.localPath,
      thumbnailUrl: body.thumbnailRemotePath,
      fileName: body.displayName,
      sizeBytes: body.fileSize,
      width: body.width?.toInt(),
      height: body.height?.toInt(),
    );
  } else if (body is em.ChatVoiceMessageBody) {
    msgType = MessageType.voice;
    attachment = Attachment(
      remoteUrl: body.remotePath,
      localPath: body.localPath,
      fileName: body.displayName,
      sizeBytes: body.fileSize,
      durationMs: body.duration * 1000,
    );
  } else if (body is em.ChatVideoMessageBody) {
    msgType = MessageType.video;
    // 优先使用远端封面 URL，缺失时回退到本地封面路径
    final thumbSource =
        (body.thumbnailRemotePath != null && body.thumbnailRemotePath!.isNotEmpty)
            ? body.thumbnailRemotePath
            : body.thumbnailLocalPath;
    attachment = Attachment(
      remoteUrl: body.remotePath,
      localPath: body.localPath,
      thumbnailUrl: thumbSource,
      fileName: body.displayName,
      sizeBytes: body.fileSize,
      width: body.width?.toInt(),
      height: body.height?.toInt(),
      durationMs: (body.duration ?? 0) * 1000,
    );
  } else if (body is em.ChatFileMessageBody) {
    msgType = MessageType.file;
    attachment = Attachment(
      remoteUrl: body.remotePath,
      localPath: body.localPath,
      fileName: body.displayName,
      sizeBytes: body.fileSize,
    );
  } else if (body is em.ChatLocationMessageBody) {
    msgType = MessageType.location;
    location = Location(
      latitude: body.latitude,
      longitude: body.longitude,
      name: body.buildingName,
      address: body.address,
    );
  } else if (body is em.ChatCustomMessageBody) {
    // 识别名片自定义消息
    if (body.event == MessageTypeIds.userCard) {
      msgType = MessageType.userCard;
      final params = body.params ?? const <String, String>{};
      card = UserCard(
        userId: params['userId'] ?? params['uid'] ?? '',
        nickname: params['nickname'],
        avatarUrl: params['avatarUrl'] ?? params['avatar'],
      );
    } else {
      msgType = MessageType.text;
      text = '[自定义消息: ${body.event}]';
    }
  }

  // 解析消息状态
  final MessageStatus status;
  if (statusOverride != null) {
    status = statusOverride;
  } else if (!isSend) {
    status = MessageStatus.received;
  } else {
    switch (sdkMsg.status) {
      case em.MessageStatus.CREATE:
      case em.MessageStatus.PROGRESS:
        status = MessageStatus.sending;
      case em.MessageStatus.SUCCESS:
        status = MessageStatus.sent;
      case em.MessageStatus.FAIL:
        status = MessageStatus.failed;
    }
  }

  // 将 attributes 安全转换为 Map<String, String>
  final ext = <String, String>{};
  final rawAttr = sdkMsg.attributes;
  if (rawAttr != null) {
    for (final entry in rawAttr.entries) {
      ext[entry.key] = entry.value?.toString() ?? '';
    }
  }

  // 会话 ID：单聊取对端 ID，群聊取群 ID
  final convId = sdkMsg.conversationId ??
      (isSend ? (sdkMsg.to ?? '') : (sdkMsg.from ?? ''));

  return Message(
    messageId: sdkMsg.msgId,
    localId: localIdOverride ?? sdkMsg.msgId,
    conversationId: convId,
    conversationType: convType,
    from: sdkMsg.from ?? '',
    to: sdkMsg.to ?? '',
    type: msgType,
    text: text,
    attachment: attachment,
    location: location,
    card: card,
    timestamp: sdkMsg.serverTime > 0 ? sdkMsg.serverTime : sdkMsg.localTime,
    localTimestamp: sdkMsg.localTime,
    status: status,
    direction: direction,
    ext: Map<String, String>.unmodifiable(ext),
  );
}

/// 将环信 SDK 的 ChatConversation 异步映射为 catalog Conversation。
Future<Conversation> sdkConversationToCatalog(
  em.ChatConversation conv, {
  User? cachedUser,
  Group? cachedGroup,
  bool? isMutedOverride,
}) async {
  // 读取未读数与最后一条消息
  final unread = await conv.unreadCount();
  final lastSdkMsg = await conv.latestMessage();
  final lastMsg = lastSdkMsg != null ? sdkMessageToCatalog(lastSdkMsg) : null;
  final convType = sdkConvTypeToCatalog(conv.type);

  // 读取免打扰状态（SDK 支持 remindType 查询）
  bool isMuted = isMutedOverride ?? false;
  if (isMutedOverride == null) {
    try {
      final remind = await conv.remindType();
      isMuted = remind == em.ChatPushRemindType.NONE;
    } catch (_) {
      // 部分离线或旧会话读取 remindType 可能报错，默认不静音
    }
  }

  // 名称与头像优先取缓存资料
  final name = convType == ConversationType.group
      ? (cachedGroup?.name ?? conv.id)
      : (cachedUser?.nickname ?? conv.id);
  final avatarUrl = convType == ConversationType.group
      ? null
      : cachedUser?.avatarUrl;

  return Conversation(
    conversationId: conv.id,
    type: convType,
    unreadCount: unread,
    lastMessage: lastMsg,
    lastMessageAt: lastMsg?.timestamp ?? 0,
    isPinned: conv.isPinned,
    isMuted: isMuted,
    name: name,
    avatarUrl: avatarUrl,
  );
}

/// 将环信 SDK 的 ChatGroup 映射为 catalog Group。
Group sdkGroupToCatalog(em.ChatGroup g) {
  return Group(
    groupId: g.groupId,
    name: g.groupName,
    description: g.desc,
    announcement: g.announcement,
    ownerId: g.owner,
    memberCount: g.memberCount ?? 0,
  );
}

/// emkit 一期统一内存数据层。
/// 遵循 docs/data-layer.md 与 AGENTS.md：
/// - 只维护内存视图，不重复持久化 SDK 已有数据；
/// - 所有写入按主键幂等 upsert，避免重复数据；
/// - 切换用户或登出时通过 [clear] 彻底清空数据。
class EmDataLayer {
  EmDataLayer();

  // ---- 会话列表 ----
  final Map<String, Conversation> _conversations = {};
  final StreamController<List<Conversation>> _convController =
      StreamController<List<Conversation>>.broadcast();

  /// 当前有序会话列表（置顶优先，其次按 lastMessageAt 降序）
  List<Conversation> get conversations {
    final list = _conversations.values.toList();
    list.sort((a, b) {
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      final timeCmp = b.lastMessageAt.compareTo(a.lastMessageAt);
      if (timeCmp != 0) return timeCmp;
      return a.conversationId.compareTo(b.conversationId);
    });
    return List<Conversation>.unmodifiable(list);
  }

  /// 会话列表变更流
  Stream<List<Conversation>> get conversationStream => _convController.stream;

  // ---- 活跃消息窗口 ----
  String? _activeConversationId;
  ConversationType? _activeConversationType;
  final Map<String, Message> _messagesById = {};
  final Map<String, String> _localToServerId = {};
  final StreamController<List<Message>> _msgController =
      StreamController<List<Message>>.broadcast();

  /// 当前打开的会话 ID
  String? get activeConversationId => _activeConversationId;

  /// 当前打开的会话类型
  ConversationType? get activeConversationType => _activeConversationType;

  /// 当前活跃窗口的有序消息列表（按时间升序，发送中排末尾）
  List<Message> get messages {
    final list = _messagesById.values.toList();
    list.sort((a, b) {
      if (a.status == MessageStatus.sending && b.status != MessageStatus.sending) {
        return 1;
      }
      if (a.status != MessageStatus.sending && b.status == MessageStatus.sending) {
        return -1;
      }
      final timeCmp = a.timestamp.compareTo(b.timestamp);
      if (timeCmp != 0) return timeCmp;
      return a.messageId.compareTo(b.messageId);
    });
    return List<Message>.unmodifiable(list);
  }

  /// 活跃消息窗口变更流
  Stream<List<Message>> get messageStream => _msgController.stream;

  // ---- 联系人列表 ----
  final Map<String, User> _contacts = {};
  final StreamController<List<User>> _contactController =
      StreamController<List<User>>.broadcast();

  /// 当前联系人列表（按 userId 升序）
  List<User> get contacts {
    final list = _contacts.values.toList()
      ..sort((a, b) => a.userId.compareTo(b.userId));
    return List<User>.unmodifiable(list);
  }

  /// 联系人列表变更流
  Stream<List<User>> get contactStream => _contactController.stream;

  // ---- 好友申请列表（按 userId 幂等，同一人保留最新） ----
  final Map<String, ContactRequest> _contactRequests = {};
  final StreamController<List<ContactRequest>> _requestController =
      StreamController<List<ContactRequest>>.broadcast();

  /// 当前好友申请列表（按时间降序）
  List<ContactRequest> get contactRequests {
    final list = _contactRequests.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return List<ContactRequest>.unmodifiable(list);
  }

  /// 待处理好友申请数量
  int get pendingRequestCount => _contactRequests.values
      .where((r) => r.status == ContactRequestStatus.pending)
      .length;

  /// 好友申请列表变更流
  Stream<List<ContactRequest>> get contactRequestStream =>
      _requestController.stream;

  // ---- 群组与群成员 ----
  final Map<String, Group> _groups = {};
  final Map<String, Map<String, GroupMember>> _groupMembers = {};
  final StreamController<List<Group>> _groupController =
      StreamController<List<Group>>.broadcast();

  /// 当前已加入群组列表
  List<Group> get groups {
    final list = _groups.values.toList()
      ..sort((a, b) => a.groupId.compareTo(b.groupId));
    return List<Group>.unmodifiable(list);
  }

  /// 群组列表变更流
  Stream<List<Group>> get groupStream => _groupController.stream;

  /// 获取指定群组的成员缓存
  List<GroupMember> groupMembers(String groupId) {
    final map = _groupMembers[groupId];
    if (map == null) return const [];
    return List<GroupMember>.unmodifiable(map.values);
  }

  /// 获取指定群组详情缓存
  Group? getGroup(String groupId) => _groups[groupId];

  // ---- 用户资料缓存（由宿主 UserProvider 异步补齐） ----
  final Map<String, User> _users = {};
  final StreamController<Map<String, User>> _userController =
      StreamController<Map<String, User>>.broadcast();

  /// 用户资料缓存只读视图
  Map<String, User> get users => Map<String, User>.unmodifiable(_users);

  /// 用户资料更新流
  Stream<Map<String, User>> get userStream => _userController.stream;

  /// 获取单个用户资料（不存在时返回 null）
  User? getUser(String userId) => _users[userId];

  // ==================== 会话操作 ====================

  /// 全量替换会话列表
  void setConversations(List<Conversation> items) {
    _conversations.clear();
    for (final item in items) {
      _conversations[item.conversationId] = item;
    }
    _notifyConversations();
  }

  /// 幂等更新单条会话
  void upsertConversation(Conversation conv) {
    _conversations[conv.conversationId] = conv;
    _notifyConversations();
  }

  /// 删除单条会话
  void removeConversation(String conversationId) {
    if (_conversations.remove(conversationId) != null) {
      _notifyConversations();
    }
  }

  /// 更新单条会话的部分属性
  void updateConversation(
    String conversationId, {
    int? unreadCount,
    bool? isPinned,
    bool? isMuted,
    Message? lastMessage,
    bool clearLastMessage = false,
  }) {
    final old = _conversations[conversationId];
    if (old == null) return;
    final nextLast = clearLastMessage ? null : (lastMessage ?? old.lastMessage);
    _conversations[conversationId] = Conversation(
      conversationId: old.conversationId,
      type: old.type,
      unreadCount: unreadCount ?? old.unreadCount,
      lastMessage: nextLast,
      lastMessageAt: nextLast?.timestamp ?? (clearLastMessage ? 0 : old.lastMessageAt),
      isPinned: isPinned ?? old.isPinned,
      isMuted: isMuted ?? old.isMuted,
      name: old.name,
      avatarUrl: old.avatarUrl,
    );
    _notifyConversations();
  }

  void _notifyConversations() {
    if (!_convController.isClosed) {
      _convController.add(conversations);
    }
  }

  // ==================== 消息窗口操作 ====================

  /// 激活某会话的消息窗口（清空旧窗口，等待 loadHistory 或手动填充）
  void activateMessageWindow(String conversationId, ConversationType type) {
    _activeConversationId = conversationId;
    _activeConversationType = type;
    _messagesById.clear();
    _localToServerId.clear();
    _notifyMessages();
  }

  /// 关闭消息窗口
  void closeMessageWindow() {
    _activeConversationId = null;
    _activeConversationType = null;
    _messagesById.clear();
    _localToServerId.clear();
    _notifyMessages();
  }

  /// 幂等写入单条消息（如果属于当前活跃窗口则进入窗口；否则忽略）
  void upsertMessage(Message message, {bool forceActive = false}) {
    // 若已从 localId 迁移为 serverId，则跳过旧 localId 避免重复
    if (_localToServerId.containsKey(message.messageId)) return;
    if (!forceActive &&
        _activeConversationId != null &&
        message.conversationId != _activeConversationId) {
      return;
    }
    _messagesById[message.messageId] = message;
    _notifyMessages();
  }

  /// 批量写入消息（例如拉取历史消息）
  void upsertMessages(List<Message> items, {bool forceActive = false}) {
    for (final m in items) {
      if (_localToServerId.containsKey(m.messageId)) continue;
      if (!forceActive &&
          _activeConversationId != null &&
          m.conversationId != _activeConversationId) {
        continue;
      }
      _messagesById[m.messageId] = m;
    }
    _notifyMessages();
  }

  /// 发送成功后，将 localId 条目原子替换为 serverId 条目
  void replaceLocalMessageWithServer(String localId, Message serverMsg) {
    _messagesById.remove(localId);
    _localToServerId[localId] = serverMsg.messageId;
    if (_activeConversationId == null ||
        serverMsg.conversationId == _activeConversationId) {
      _messagesById[serverMsg.messageId] = serverMsg;
    }
    _notifyMessages();
  }

  /// 标记消息发送失败
  void markMessageFailed(String localId) {
    final old = _messagesById[localId];
    if (old == null) return;
    _messagesById[localId] = Message(
      messageId: old.messageId,
      localId: old.localId,
      conversationId: old.conversationId,
      conversationType: old.conversationType,
      from: old.from,
      to: old.to,
      type: old.type,
      text: old.text,
      attachment: old.attachment,
      location: old.location,
      card: old.card,
      timestamp: old.timestamp,
      localTimestamp: old.localTimestamp,
      status: MessageStatus.failed,
      direction: old.direction,
      ext: old.ext,
    );
    _notifyMessages();
  }

  /// 从活跃窗口移除指定消息（删除或撤回）
  void removeMessage(String messageId) {
    final mappedId = _localToServerId[messageId] ?? messageId;
    final removedA = _messagesById.remove(messageId);
    final removedB = _messagesById.remove(mappedId);
    if (removedA != null || removedB != null) {
      _notifyMessages();
    }
  }

  /// 清空当前活跃窗口消息（如清空聊天记录）
  void clearActiveMessages(String conversationId) {
    if (_activeConversationId == conversationId) {
      _messagesById.clear();
      _localToServerId.clear();
      _notifyMessages();
    }
  }

  /// 根据 messageId 或 localId 在窗口内查找消息
  Message? findMessage(String messageId) {
    final direct = _messagesById[messageId];
    if (direct != null) return direct;
    final serverId = _localToServerId[messageId];
    if (serverId != null) return _messagesById[serverId];
    return null;
  }

  void _notifyMessages() {
    if (!_msgController.isClosed) {
      _msgController.add(messages);
    }
  }

  // ==================== 联系人与好友申请 ====================

  /// 全量设置联系人列表
  void setContacts(List<User> items) {
    _contacts.clear();
    for (final u in items) {
      _contacts[u.userId] = u;
      _users.putIfAbsent(u.userId, () => u);
    }
    _notifyContacts();
  }

  /// 幂等写入单个联系人
  void upsertContact(User user) {
    _contacts[user.userId] = user;
    _users[user.userId] = user;
    _notifyContacts();
  }

  /// 移除单个联系人
  void removeContact(String userId) {
    if (_contacts.remove(userId) != null) {
      _notifyContacts();
    }
  }

  /// 判断某用户是否在联系人列表中
  bool isContact(String userId) => _contacts.containsKey(userId);

  void _notifyContacts() {
    if (!_contactController.isClosed) {
      _contactController.add(contacts);
    }
  }

  /// 幂等写入好友申请（主键为 userId）
  void upsertContactRequest(ContactRequest request) {
    _contactRequests[request.userId] = request;
    _notifyRequests();
  }

  /// 更新好友申请状态
  void updateContactRequestStatus(String userId, ContactRequestStatus status) {
    final old = _contactRequests[userId];
    if (old == null) return;
    _contactRequests[userId] = ContactRequest(
      userId: old.userId,
      nickname: old.nickname,
      avatarUrl: old.avatarUrl,
      reason: old.reason,
      timestamp: old.timestamp,
      status: status,
    );
    _notifyRequests();
  }

  void _notifyRequests() {
    if (!_requestController.isClosed) {
      _requestController.add(contactRequests);
    }
  }

  // ==================== 群组与群成员 ====================

  /// 全量设置已加入群组
  void setGroups(List<Group> items) {
    _groups.clear();
    for (final g in items) {
      _groups[g.groupId] = g;
    }
    _notifyGroups();
  }

  /// 幂等写入群组信息
  void upsertGroup(Group group) {
    _groups[group.groupId] = group;
    _notifyGroups();
  }

  /// 移除群组
  void removeGroup(String groupId) {
    _groupMembers.remove(groupId);
    if (_groups.remove(groupId) != null) {
      _notifyGroups();
    }
  }

  /// 设置某群组的成员列表
  void setGroupMembers(String groupId, List<GroupMember> members) {
    final map = <String, GroupMember>{};
    for (final m in members) {
      map[m.userId] = m;
    }
    _groupMembers[groupId] = map;
  }

  void _notifyGroups() {
    if (!_groupController.isClosed) {
      _groupController.add(groups);
    }
  }

  // ==================== 用户资料 ====================

  /// 宿主主动或异步提供者批量写入用户资料
  void upsertUsers(List<User> items) {
    if (items.isEmpty) return;
    for (final u in items) {
      _users[u.userId] = u;
      if (_contacts.containsKey(u.userId)) {
        _contacts[u.userId] = u;
      }
      // 同步刷新单聊会话名称与头像
      final conv = _conversations[u.userId];
      if (conv != null && conv.type == ConversationType.single) {
        _conversations[u.userId] = Conversation(
          conversationId: conv.conversationId,
          type: conv.type,
          unreadCount: conv.unreadCount,
          lastMessage: conv.lastMessage,
          lastMessageAt: conv.lastMessageAt,
          isPinned: conv.isPinned,
          isMuted: conv.isMuted,
          name: u.nickname ?? conv.name,
          avatarUrl: u.avatarUrl ?? conv.avatarUrl,
        );
      }
    }
    if (!_userController.isClosed) {
      _userController.add(users);
    }
    _notifyContacts();
    _notifyConversations();
  }

  /// 调用宿主提供的 [provider] 批量补齐缺失用户资料
  Future<void> ensureUsers(
    Iterable<String> userIds,
    EmUserProvider? provider,
  ) async {
    if (provider == null) return;
    final missing = userIds
        .where((id) => id.isNotEmpty && !_users.containsKey(id))
        .toSet()
        .toList();
    if (missing.isEmpty) return;
    final fetched = await provider(missing);
    upsertUsers(fetched);
  }

  // ==================== 清空 ====================

  /// 登出或切换用户时彻底清空所有业务数据
  void clear() {
    _conversations.clear();
    _activeConversationId = null;
    _activeConversationType = null;
    _messagesById.clear();
    _localToServerId.clear();
    _contacts.clear();
    _contactRequests.clear();
    _groups.clear();
    _groupMembers.clear();
    _users.clear();
    _notifyConversations();
    _notifyMessages();
    _notifyContacts();
    _notifyRequests();
    _notifyGroups();
    if (!_userController.isClosed) {
      _userController.add(const {});
    }
  }
}
