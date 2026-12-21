import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:im_flutter_sdk/im_flutter_sdk.dart' as em;

import '../generated/catalog.dart';
import 'em_action.dart';

/// 解析消息扩展字段中的 msgQuote 引用元数据。
QuoteRef? parseQuoteRefFromExt(Map<String, String> ext) {
  final raw = ext['msgQuote'];
  if (raw == null || raw.isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final msgId = decoded['msgID']?.toString() ?? decoded['msgId']?.toString() ?? '';
    if (msgId.isEmpty) return null;
    final msgSender = decoded['msgSender']?.toString() ?? '';
    final msgPreview = decoded['msgPreview']?.toString() ?? '';
    final rawType = decoded['msgType']?.toString() ?? 'text';
    final msgType = MessageType.values.firstWhere(
      (t) => t.value == rawType,
      orElse: () => MessageType.text,
    );
    return QuoteRef(
      msgId: msgId,
      msgSender: msgSender,
      msgType: msgType,
      msgPreview: msgPreview,
    );
  } catch (_) {
    // 扩展字段格式不合法时忽略，避免影响正常消息渲染
    return null;
  }
}

/// 将 QuoteRef 序列化为跨端通用的 msgQuote JSON 字符串。
String encodeQuoteRefToJson(QuoteRef quote) {
  return jsonEncode(<String, dynamic>{
    'msgID': quote.msgId,
    'msgId': quote.msgId,
    'msgSender': quote.msgSender,
    'msgType': quote.msgType.value,
    'msgPreview': quote.msgPreview,
  });
}

/// 复制并局部更新不可变的 catalog [Message] 对象，避免手写遗漏二期字段。
Message copyMessageWith(
  Message source, {
  String? messageId,
  String? localId,
  String? text,
  Attachment? attachment,
  Location? location,
  UserCard? card,
  CombineBody? combine,
  QuoteRef? quote,
  bool clearQuote = false,
  bool? isEdited,
  int? editedAt,
  bool? isPinned,
  List<ReactionItem>? reactions,
  ChatThreadInfo? threadInfo,
  bool clearThreadInfo = false,
  TranslationResult? translation,
  bool clearTranslation = false,
  int? timestamp,
  MessageStatus? status,
  Map<String, String>? ext,
}) {
  return Message(
    messageId: messageId ?? source.messageId,
    localId: localId ?? source.localId,
    conversationId: source.conversationId,
    conversationType: source.conversationType,
    from: source.from,
    to: source.to,
    type: source.type,
    text: text ?? source.text,
    attachment: attachment ?? source.attachment,
    location: location ?? source.location,
    card: card ?? source.card,
    combine: combine ?? source.combine,
    quote: clearQuote ? null : (quote ?? source.quote),
    isEdited: isEdited ?? source.isEdited,
    editedAt: editedAt ?? source.editedAt,
    isPinned: isPinned ?? source.isPinned,
    reactions: reactions ?? source.reactions,
    threadInfo: clearThreadInfo ? null : (threadInfo ?? source.threadInfo),
    translation: clearTranslation ? null : (translation ?? source.translation),
    timestamp: timestamp ?? source.timestamp,
    localTimestamp: source.localTimestamp,
    status: status ?? source.status,
    direction: source.direction,
    ext: ext != null ? Map<String, String>.unmodifiable(ext) : source.ext,
  );
}

/// 生成单条消息的简要预览文本（供引用预览、合并转发摘要、置顶横幅共用）。
String formatMessagePreview(Message msg) {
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
      final name = msg.attachment?.fileName;
      return name != null && name.isNotEmpty ? '[文件] $name' : '[文件]';
    case MessageType.location:
      final name = msg.location?.name;
      return name != null && name.isNotEmpty ? '[位置] $name' : '[位置]';
    case MessageType.userCard:
      final name = msg.card?.nickname ?? msg.card?.userId ?? '';
      return name.isNotEmpty ? '[名片] $name' : '[名片]';
    case MessageType.combine:
      return '[聊天记录]';
  }
}

/// 将环信 SDK 的 ChatMessageReaction 映射为 catalog ReactionItem。
ReactionItem sdkReactionToCatalog(em.ChatMessageReaction r) {
  return ReactionItem(
    reaction: r.reaction,
    count: r.userCount,
    isAddedBySelf: r.isAddedBySelf,
    userList: List<String>.unmodifiable(r.userList),
  );
}

/// 将环信 SDK 的 ChatThread 映射为 catalog ChatThreadInfo。
ChatThreadInfo sdkThreadToCatalog(em.ChatThread t) {
  // 解析话题最后一条消息预览
  String? lastPreview;
  String? lastFrom;
  int? lastAt;
  final last = t.lastMessage;
  if (last != null) {
    final mapped = sdkMessageToCatalog(last);
    lastPreview = formatMessagePreview(mapped);
    lastFrom = mapped.from;
    lastAt = mapped.timestamp;
  }
  return ChatThreadInfo(
    threadId: t.threadId,
    threadName: t.threadName ?? '未命名话题',
    parentId: t.parentId,
    messageId: t.messageId,
    ownerId: t.owner,
    messageCount: t.messageCount,
    memberCount: t.membersCount,
    createdAt: t.createAt,
    lastMessagePreview: lastPreview,
    lastMessageFrom: lastFrom,
    lastMessageAt: lastAt,
  );
}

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

  // 解析消息体类型、文本、附件、位置、名片、合并转发
  MessageType msgType = MessageType.text;
  String? text;
  Attachment? attachment;
  Location? location;
  UserCard? card;
  CombineBody? combine;
  TranslationResult? translation;

  final body = sdkMsg.body;
  if (body is em.ChatTextMessageBody) {
    msgType = MessageType.text;
    text = body.content;
    // 若 SDK 文本体已携带译文映射，取首条写入 TranslationResult
    final transMap = body.translations;
    if (transMap != null && transMap.isNotEmpty) {
      final first = transMap.entries.first;
      translation = TranslationResult(
        messageId: sdkMsg.msgId,
        languageCode: first.key,
        translatedText: first.value,
      );
    }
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
  } else if (body is em.CombineMessageBody) {
    // 解析合并转发消息体
    msgType = MessageType.combine;
    combine = CombineBody(
      title: body.title ?? '聊天记录',
      summary: body.summary ?? '',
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

  // 将 attributes 安全转换为 Map<String, String>（Map/List 类型转为 JSON 字符串以保留 msgQuote 结构）
  final ext = <String, String>{};
  final rawAttr = sdkMsg.attributes;
  if (rawAttr != null) {
    for (final entry in rawAttr.entries) {
      final v = entry.value;
      if (v is Map || v is List) {
        ext[entry.key] = jsonEncode(v);
      } else {
        ext[entry.key] = v?.toString() ?? '';
      }
    }
  }

  // 解析引用回复元数据
  final quote = parseQuoteRefFromExt(ext);
  // 识别编辑态
  final isEdited = sdkMsg.isContentReplaced ? true : null;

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
    combine: combine,
    quote: quote,
    isEdited: isEdited,
    translation: translation,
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

  // ---- 用户资料缓存（由宿主 UserProvider 或 SDK 异步补齐） ----
  final Map<String, User> _users = {};
  // 正在请求中的用户 ID 集合（防止短时间内重复并发拉取同一用户资料）
  final Set<String> _inflightUserIds = {};
  // 本次会话已尝试拉取过的用户 ID 集合（避免对无远端资料的用户反复轮询）
  final Set<String> _attemptedUserIds = {};
  final StreamController<Map<String, User>> _userController =
      StreamController<Map<String, User>>.broadcast();

  /// 用户资料缓存只读视图
  Map<String, User> get users => Map<String, User>.unmodifiable(_users);

  /// 用户资料更新流
  Stream<Map<String, User>> get userStream => _userController.stream;

  /// 获取单个用户资料（不存在时返回 null）
  User? getUser(String userId) => _users[userId];

  /// 判断指定用户是否仍需补齐远端资料（未在请求中、未尝试过，且缺少昵称或头像）
  bool needsUserProfile(String userId) {
    if (userId.isEmpty) return false;
    if (_inflightUserIds.contains(userId) || _attemptedUserIds.contains(userId)) {
      return false;
    }
    final cached = _users[userId];
    if (cached == null) return true;
    final hasNick = cached.nickname != null && cached.nickname!.trim().isNotEmpty;
    final hasAvatar =
        cached.avatarUrl != null && cached.avatarUrl!.trim().isNotEmpty;
    return !hasNick && !hasAvatar;
  }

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
    quotingMessage.value = null;
    multiSelectMode.value = false;
    selectedMessageIds.value = const <String>{};
    highlightedMessageId.value = null;
    _notifyMessages();
  }

  /// 将内存缓存的置顶/回应/话题/译文信息合并到消息对象上
  Message _enrichMessage(Message msg) {
    final pinned = isMessagePinned(msg.conversationId, msg.messageId);
    final cachedReactions = _reactionsByMsg[msg.messageId];
    final cachedThread = getThreadForMessage(msg.messageId);
    final cachedTranslation = _translationsByMsg[msg.messageId];
    final parsedQuote = msg.quote ?? parseQuoteRefFromExt(msg.ext);
    if (!pinned &&
        cachedReactions == null &&
        cachedThread == null &&
        cachedTranslation == null &&
        parsedQuote == msg.quote) {
      return msg;
    }
    return copyMessageWith(
      msg,
      quote: parsedQuote,
      isPinned: pinned || (msg.isPinned ?? false) ? true : msg.isPinned,
      reactions: msg.reactions ?? cachedReactions,
      threadInfo: msg.threadInfo ?? cachedThread,
      translation: msg.translation ?? cachedTranslation,
    );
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
    _messagesById[message.messageId] = _enrichMessage(message);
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
      _messagesById[m.messageId] = _enrichMessage(m);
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
    _messagesById[localId] = copyMessageWith(old, status: MessageStatus.failed);
    _notifyMessages();
  }

  // ==================== 二期扩展数据：置顶 / 回应 / 话题 / 译文 / 聊天交互态 ====================

  // 会话置顶消息表（conversationId -> List<PinnedMessageInfo>）
  final Map<String, List<PinnedMessageInfo>> _pinnedByConv = {};
  final StreamController<Map<String, List<PinnedMessageInfo>>> _pinnedController =
      StreamController<Map<String, List<PinnedMessageInfo>>>.broadcast();

  /// 置顶消息变更流
  Stream<Map<String, List<PinnedMessageInfo>>> get pinnedStream =>
      _pinnedController.stream;

  /// 获取指定会话的置顶消息列表
  List<PinnedMessageInfo> getPinnedMessages(String conversationId) {
    return List<PinnedMessageInfo>.unmodifiable(
      _pinnedByConv[conversationId] ?? const [],
    );
  }

  /// 判断某消息是否已置顶
  bool isMessagePinned(String conversationId, String messageId) {
    final list = _pinnedByConv[conversationId];
    if (list == null) return false;
    return list.any((p) => p.messageId == messageId);
  }

  /// 全量设置指定会话的置顶消息列表，并同步更新活跃消息的 isPinned 字段
  void setPinnedMessages(String conversationId, List<PinnedMessageInfo> items) {
    _pinnedByConv[conversationId] = List<PinnedMessageInfo>.from(items);
    final pinnedIds = items.map((e) => e.messageId).toSet();
    bool msgChanged = false;
    for (final entry in _messagesById.entries.toList()) {
      if (entry.value.conversationId == conversationId) {
        final nextPinned = pinnedIds.contains(entry.key);
        if ((entry.value.isPinned ?? false) != nextPinned) {
          _messagesById[entry.key] =
              copyMessageWith(entry.value, isPinned: nextPinned);
          msgChanged = true;
        }
      }
    }
    _notifyPinned();
    if (msgChanged) _notifyMessages();
  }

  /// 幂等新增一条置顶消息
  void addPinnedMessage(PinnedMessageInfo info) {
    final list = _pinnedByConv.putIfAbsent(info.conversationId, () => []);
    list.removeWhere((p) => p.messageId == info.messageId);
    list.insert(0, info);
    final msg = _messagesById[info.messageId];
    if (msg != null) {
      _messagesById[info.messageId] = copyMessageWith(msg, isPinned: true);
      _notifyMessages();
    }
    _notifyPinned();
  }

  /// 移除一条置顶消息
  void removePinnedMessage(String conversationId, String messageId) {
    final list = _pinnedByConv[conversationId];
    list?.removeWhere((p) => p.messageId == messageId);
    final msg = _messagesById[messageId];
    if (msg != null) {
      _messagesById[messageId] = copyMessageWith(msg, isPinned: false);
      _notifyMessages();
    }
    _notifyPinned();
  }

  void _notifyPinned() {
    if (!_pinnedController.isClosed) {
      _pinnedController.add(
        Map<String, List<PinnedMessageInfo>>.unmodifiable(
          _pinnedByConv.map(
            (k, v) => MapEntry(k, List<PinnedMessageInfo>.unmodifiable(v)),
          ),
        ),
      );
    }
  }

  // 消息表情回应表（messageId -> List<ReactionItem>）
  final Map<String, List<ReactionItem>> _reactionsByMsg = {};
  final StreamController<Map<String, List<ReactionItem>>> _reactionController =
      StreamController<Map<String, List<ReactionItem>>>.broadcast();

  /// 表情回应变更流
  Stream<Map<String, List<ReactionItem>>> get reactionStream =>
      _reactionController.stream;

  /// 获取某条消息的表情回应列表
  List<ReactionItem> getReactions(String messageId) {
    return List<ReactionItem>.unmodifiable(
      _reactionsByMsg[messageId] ?? const [],
    );
  }

  /// 幂等更新某条消息的表情回应列表，并同步刷新活跃消息对象
  void setReactions(String messageId, List<ReactionItem> items) {
    final filtered = items.where((r) => r.count > 0).toList();
    if (filtered.isEmpty) {
      _reactionsByMsg.remove(messageId);
    } else {
      _reactionsByMsg[messageId] = filtered;
    }
    final msg = _messagesById[messageId];
    if (msg != null) {
      _messagesById[messageId] = copyMessageWith(
        msg,
        reactions: List<ReactionItem>.unmodifiable(filtered),
      );
      _notifyMessages();
    }
    if (!_reactionController.isClosed) {
      _reactionController.add(
        Map<String, List<ReactionItem>>.unmodifiable(_reactionsByMsg),
      );
    }
  }

  // 群话题概览表（threadId -> ChatThreadInfo，以及 messageId -> threadId 索引）
  final Map<String, ChatThreadInfo> _threadsById = {};
  final Map<String, String> _msgIdToThreadId = {};
  final StreamController<List<ChatThreadInfo>> _threadController =
      StreamController<List<ChatThreadInfo>>.broadcast();

  /// 群话题列表变更流
  Stream<List<ChatThreadInfo>> get threadStream => _threadController.stream;

  /// 获取指定群组的全部话题（按创建时间降序）
  List<ChatThreadInfo> getThreadsForGroup(String groupId) {
    final list = _threadsById.values
        .where((t) => t.parentId == groupId)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List<ChatThreadInfo>.unmodifiable(list);
  }

  /// 按 threadId 获取话题详情缓存
  ChatThreadInfo? getThread(String threadId) => _threadsById[threadId];

  /// 按父消息 messageId 获取关联话题
  ChatThreadInfo? getThreadForMessage(String messageId) {
    final tid = _msgIdToThreadId[messageId];
    return tid != null ? _threadsById[tid] : null;
  }

  /// 幂等写入话题概览并同步更新对应父消息的 threadInfo
  void upsertThread(ChatThreadInfo info) {
    _threadsById[info.threadId] = info;
    if (info.messageId.isNotEmpty) {
      _msgIdToThreadId[info.messageId] = info.threadId;
      final msg = _messagesById[info.messageId];
      if (msg != null) {
        _messagesById[info.messageId] =
            copyMessageWith(msg, threadInfo: info);
        _notifyMessages();
      }
    }
    _notifyThreads();
  }

  /// 批量写入话题概览
  void upsertThreads(List<ChatThreadInfo> items) {
    for (final info in items) {
      _threadsById[info.threadId] = info;
      if (info.messageId.isNotEmpty) {
        _msgIdToThreadId[info.messageId] = info.threadId;
        final msg = _messagesById[info.messageId];
        if (msg != null) {
          _messagesById[info.messageId] =
              copyMessageWith(msg, threadInfo: info);
        }
      }
    }
    _notifyMessages();
    _notifyThreads();
  }

  /// 移除已解散的话题
  void removeThread(String threadId) {
    final old = _threadsById.remove(threadId);
    if (old != null) {
      _msgIdToThreadId.remove(old.messageId);
      final msg = _messagesById[old.messageId];
      if (msg != null) {
        _messagesById[old.messageId] =
            copyMessageWith(msg, clearThreadInfo: true);
        _notifyMessages();
      }
      _notifyThreads();
    }
  }

  void _notifyThreads() {
    if (!_threadController.isClosed) {
      _threadController.add(List<ChatThreadInfo>.unmodifiable(_threadsById.values));
    }
  }

  // 消息译文缓存（messageId -> TranslationResult）
  final Map<String, TranslationResult> _translationsByMsg = {};
  final StreamController<Map<String, TranslationResult>> _translationController =
      StreamController<Map<String, TranslationResult>>.broadcast();

  /// 消息译文变更流
  Stream<Map<String, TranslationResult>> get translationStream =>
      _translationController.stream;

  /// 获取某条消息的译文缓存
  TranslationResult? getTranslation(String messageId) =>
      _translationsByMsg[messageId];

  /// 写入某条消息的译文并同步更新活跃消息对象
  void setTranslation(TranslationResult result) {
    _translationsByMsg[result.messageId] = result;
    final msg = _messagesById[result.messageId];
    if (msg != null) {
      _messagesById[result.messageId] =
          copyMessageWith(msg, translation: result);
      _notifyMessages();
    }
    if (!_translationController.isClosed) {
      _translationController.add(
        Map<String, TranslationResult>.unmodifiable(_translationsByMsg),
      );
    }
  }

  /// 收起/清除某条消息的译文展示
  void clearTranslation(String messageId) {
    if (_translationsByMsg.remove(messageId) == null) return;
    final msg = _messagesById[messageId];
    if (msg != null) {
      _messagesById[messageId] = copyMessageWith(msg, clearTranslation: true);
      _notifyMessages();
    }
    if (!_translationController.isClosed) {
      _translationController.add(
        Map<String, TranslationResult>.unmodifiable(_translationsByMsg),
      );
    }
  }

  /// 更新已编辑消息的文本与编辑态
  void markMessageEdited(String messageId, String newText, int editedAt) {
    final msg = findMessage(messageId);
    if (msg == null) return;
    final updated = copyMessageWith(
      msg,
      text: newText,
      isEdited: true,
      editedAt: editedAt,
    );
    _messagesById[updated.messageId] = updated;
    _notifyMessages();
  }

  // ---- 聊天页交互态（由内置插件与聊天页协同读写） ----

  /// 当前正在引用回复的消息
  final ValueNotifier<Message?> quotingMessage = ValueNotifier<Message?>(null);

  /// 当前是否处于消息多选模式
  final ValueNotifier<bool> multiSelectMode = ValueNotifier<bool>(false);

  /// 多选模式下已勾选的消息 ID 集合
  final ValueNotifier<Set<String>> selectedMessageIds =
      ValueNotifier<Set<String>>(const <String>{});

  /// 点击引用块跳转时临时高亮的原消息 ID
  final ValueNotifier<String?> highlightedMessageId =
      ValueNotifier<String?>(null);

  /// 进入多选模式并可选预选一条消息
  void enterMultiSelectMode({String? initialMessageId}) {
    multiSelectMode.value = true;
    selectedMessageIds.value = initialMessageId != null
        ? <String>{initialMessageId}
        : const <String>{};
  }

  /// 切换勾选某条消息
  void toggleMessageSelection(String messageId) {
    final next = Set<String>.from(selectedMessageIds.value);
    if (next.contains(messageId)) {
      next.remove(messageId);
    } else {
      next.add(messageId);
    }
    selectedMessageIds.value = Set<String>.unmodifiable(next);
  }

  /// 退出多选模式并清空已选集合
  void exitMultiSelectMode() {
    multiSelectMode.value = false;
    selectedMessageIds.value = const <String>{};
  }

  /// 触发短暂高亮指定原消息（例如点击引用块跳转）
  void highlightMessage(String messageId) {
    highlightedMessageId.value = messageId;
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (highlightedMessageId.value == messageId) {
        highlightedMessageId.value = null;
      }
    });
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
      if (u.userId.isEmpty) continue;
      // 合并已有资料，避免局部更新把已有非空昵称或头像覆盖为空
      final prev = _users[u.userId];
      final nextNick = (u.nickname != null && u.nickname!.trim().isNotEmpty)
          ? u.nickname!.trim()
          : prev?.nickname;
      final nextAvatar = (u.avatarUrl != null && u.avatarUrl!.trim().isNotEmpty)
          ? u.avatarUrl!.trim()
          : prev?.avatarUrl;
      final merged = User(
        userId: u.userId,
        nickname: nextNick,
        avatarUrl: nextAvatar,
      );
      _users[u.userId] = merged;
      if (_contacts.containsKey(u.userId)) {
        _contacts[u.userId] = merged;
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
          name: merged.nickname ?? conv.name,
          avatarUrl: merged.avatarUrl ?? conv.avatarUrl,
        );
      }
    }
    if (!_userController.isClosed) {
      _userController.add(users);
    }
    _notifyContacts();
    _notifyConversations();
  }

  /// 调用宿主提供的 [provider]（或回退 [fallbackFetcher]）批量补齐缺失用户资料
  Future<void> ensureUsers(
    Iterable<String> userIds,
    EmUserProvider? provider, {
    Future<List<User>> Function(List<String> userIds)? fallbackFetcher,
  }) async {
    final fetcher = provider ?? fallbackFetcher;
    if (fetcher == null) return;
    // 筛选尚未拥有完整资料且未在拉取中的 userId，去重后批量查询
    final missing = userIds.where(needsUserProfile).toSet().toList();
    if (missing.isEmpty) return;
    _inflightUserIds.addAll(missing);
    _attemptedUserIds.addAll(missing);
    try {
      final fetched = await fetcher(missing);
      if (fetched.isNotEmpty) {
        upsertUsers(fetched);
      }
    } finally {
      _inflightUserIds.removeAll(missing);
    }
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
    _inflightUserIds.clear();
    _attemptedUserIds.clear();
    _pinnedByConv.clear();
    _reactionsByMsg.clear();
    _threadsById.clear();
    _msgIdToThreadId.clear();
    _translationsByMsg.clear();
    quotingMessage.value = null;
    multiSelectMode.value = false;
    selectedMessageIds.value = const <String>{};
    highlightedMessageId.value = null;
    _notifyConversations();
    _notifyMessages();
    _notifyContacts();
    _notifyRequests();
    _notifyGroups();
    _notifyPinned();
    _notifyThreads();
    if (!_reactionController.isClosed) {
      _reactionController.add(const {});
    }
    if (!_translationController.isClosed) {
      _translationController.add(const {});
    }
    if (!_userController.isClosed) {
      _userController.add(const {});
    }
  }
}
