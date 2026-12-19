// emkit 数据层实体类型（kit 自定义，供 spec/generated/dart/catalog.dart 使用）。
// catalog version 0.1.0

/// 消息发送状态
enum MessageSendStatus { sending, sent, failed }

/// 消息类型
enum MessageBodyType { text, image, voice, video, file, location, custom }

/// 消息实体（kit 数据层内存视图）
class Message {
  /// 消息 ID（发送成功前为本地 id，成功后为服务端 id）
  final String messageId;

  /// 本地临时 id（发送成功后替换为服务端 id 时，本地 id 保留为别名）
  final String localId;

  final String conversationId;
  final String from;
  final String to;
  final MessageBodyType bodyType;
  final String? text; // 文本消息内容
  final int serverTime; // 服务端时间戳（ms）
  final int localTime; // 本地时间戳（ms）
  final bool isSelf; // 是否自己发送
  final MessageSendStatus sendStatus; // 仅自己发送的消息有意义
  final Map<String, dynamic>? ext; // attributes

  const Message({
    required this.messageId,
    required this.localId,
    required this.conversationId,
    required this.from,
    required this.to,
    required this.bodyType,
    this.text,
    required this.serverTime,
    required this.localTime,
    required this.isSelf,
    required this.sendStatus,
    this.ext,
  });

  Message copyWith({
    String? messageId,
    MessageSendStatus? sendStatus,
    Map<String, dynamic>? ext,
  }) {
    return Message(
      messageId: messageId ?? this.messageId,
      localId: localId,
      conversationId: conversationId,
      from: from,
      to: to,
      bodyType: bodyType,
      text: text,
      serverTime: serverTime,
      localTime: localTime,
      isSelf: isSelf,
      sendStatus: sendStatus ?? this.sendStatus,
      ext: ext ?? this.ext,
    );
  }
}

/// 会话实体（kit 数据层内存视图）
class Conversation {
  final String conversationId;
  final String type; // 'single' | 'group'
  final int unreadCount;
  final Message? lastMessage;
  final bool isPinned;

  const Conversation({
    required this.conversationId,
    required this.type,
    required this.unreadCount,
    this.lastMessage,
    this.isPinned = false,
  });
}

/// 用户资料
class User {
  final String userId;
  final String? nickname;
  final String? avatarUrl;

  const User({required this.userId, this.nickname, this.avatarUrl});
}

/// 好友申请
class ContactRequest {
  final String userId;
  final String? reason;

  const ContactRequest({required this.userId, this.reason});
}

/// 群组
class Group {
  final String groupId;
  final String? name;
  final String? description;
  final int memberCount;

  const Group({
    required this.groupId,
    this.name,
    this.description,
    required this.memberCount,
  });
}

/// 群成员
class GroupMember {
  final String groupId;
  final String userId;
  final bool isOwner;

  const GroupMember({
    required this.groupId,
    required this.userId,
    required this.isOwner,
  });
}
