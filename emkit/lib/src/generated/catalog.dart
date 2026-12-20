// 由 tools/catalog/gen.mjs 根据 spec/catalog.json 生成，请勿手工修改。
// catalog version 0.2.0

import 'op.dart';
import 'models.dart';

/// 会话类型（一期不含聊天室）
enum ConversationType {
  single('single'),
  group('group');

  const ConversationType(this.value);
  final String value;
}

/// 选择成员时的候选来源
enum CandidateSource {
  contacts('contacts'),
  groupMembers('groupMembers');

  const CandidateSource(this.value);
  final String value;
}

/// 拍摄模式
enum CaptureMode {
  photo('photo'),
  video('video');

  const CaptureMode(this.value);
  final String value;
}

/// 系统权限
enum PermissionKind {
  camera('camera'),
  photoLibrary('photoLibrary'),
  microphone('microphone'),
  location('location');

  const PermissionKind(this.value);
  final String value;
}

/// 连接状态
enum ConnectionState {
  connecting('connecting'),
  connected('connected'),
  disconnected('disconnected');

  const ConnectionState(this.value);
  final String value;
}

/// 消息类型，取值与 messageTypes 一致
enum MessageType {
  text('text'),
  image('image'),
  voice('voice'),
  video('video'),
  file('file'),
  location('location'),
  userCard('userCard'),
  combine('combine');

  const MessageType(this.value);
  final String value;
}

/// 消息状态
enum MessageStatus {
  sending('sending'),
  sent('sent'),
  failed('failed'),
  received('received');

  const MessageStatus(this.value);
  final String value;
}

/// 消息方向
enum MessageDirection {
  send('send'),
  receive('receive');

  const MessageDirection(this.value);
  final String value;
}

/// 群成员角色
enum GroupMemberRole {
  owner('owner'),
  admin('admin'),
  member('member');

  const GroupMemberRole(this.value);
  final String value;
}

/// 好友申请状态
enum ContactRequestStatus {
  pending('pending'),
  accepted('accepted'),
  declined('declined');

  const ContactRequestStatus(this.value);
  final String value;
}

/// 会话
class Conversation {
  const Conversation({required this.conversationId, required this.type, required this.unreadCount, this.lastMessage, required this.lastMessageAt, required this.isPinned, required this.isMuted, this.name, this.avatarUrl});
  final String conversationId;
  final ConversationType type;
  final int unreadCount;
  final Message? lastMessage;
  final int lastMessageAt;
  final bool isPinned;
  final bool isMuted;
  final String? name;
  final String? avatarUrl;
}

/// 消息（主键 messageId；发送中为本地 id，确认后换成服务端 id，localId 保留为别名）
class Message {
  const Message({required this.messageId, required this.localId, required this.conversationId, required this.conversationType, required this.from, required this.to, required this.type, this.text, this.attachment, this.location, this.card, this.combine, this.quote, this.isEdited, this.editedAt, this.isPinned, this.reactions, this.threadInfo, this.translation, required this.timestamp, required this.localTimestamp, required this.status, required this.direction, required this.ext});
  final String messageId;
  final String localId;
  final String conversationId;
  final ConversationType conversationType;
  final String from;
  final String to;
  final MessageType type;
  final String? text;
  final Attachment? attachment;
  final Location? location;
  final UserCard? card;
  final CombineBody? combine;
  final QuoteRef? quote;
  final bool? isEdited;
  final int? editedAt;
  final bool? isPinned;
  final List<ReactionItem>? reactions;
  final ChatThreadInfo? threadInfo;
  final TranslationResult? translation;
  final int timestamp;
  final int localTimestamp;
  final MessageStatus status;
  final MessageDirection direction;
  final Map<String, String> ext;
}

/// 用户资料（主键 userId）
class User {
  const User({required this.userId, this.nickname, this.avatarUrl});
  final String userId;
  final String? nickname;
  final String? avatarUrl;
}

/// 好友申请（主键 userId，同一人多次申请只保留最新一条）
class ContactRequest {
  const ContactRequest({required this.userId, this.nickname, this.avatarUrl, this.reason, required this.timestamp, required this.status});
  final String userId;
  final String? nickname;
  final String? avatarUrl;
  final String? reason;
  final int timestamp;
  final ContactRequestStatus status;
}

/// 群组（主键 groupId）
class Group {
  const Group({required this.groupId, this.name, this.description, this.announcement, this.ownerId, required this.memberCount});
  final String groupId;
  final String? name;
  final String? description;
  final String? announcement;
  final String? ownerId;
  final int memberCount;
}

/// 群成员（主键 groupId + userId）
class GroupMember {
  const GroupMember({required this.groupId, required this.userId, required this.role});
  final String groupId;
  final String userId;
  final GroupMemberRole role;
}

/// 位置，坐标使用 GCJ-02
class Location {
  const Location({required this.latitude, required this.longitude, this.name, this.address});
  final double latitude;
  final double longitude;
  final String? name;
  final String? address;
}

/// 消息附件（图片、语音、视频、文件），按消息类型填写需要的字段
class Attachment {
  const Attachment({this.remoteUrl, this.localPath, this.thumbnailUrl, this.fileName, this.mimeType, this.sizeBytes, this.width, this.height, this.durationMs});
  final String? remoteUrl;
  final String? localPath;
  final String? thumbnailUrl;
  final String? fileName;
  final String? mimeType;
  final int? sizeBytes;
  final int? width;
  final int? height;
  final int? durationMs;
}

/// 选择或录制得到的本地文件
class MediaFile {
  const MediaFile({required this.localPath, this.mimeType, this.fileName, this.sizeBytes, this.width, this.height, this.durationMs});
  final String localPath;
  final String? mimeType;
  final String? fileName;
  final int? sizeBytes;
  final int? width;
  final int? height;
  final int? durationMs;
}

/// 名片消息内容（自定义消息 userCard）
class UserCard {
  const UserCard({required this.userId, this.nickname, this.avatarUrl});
  final String userId;
  final String? nickname;
  final String? avatarUrl;
}

/// 合并转发消息体（COMBINE）
class CombineBody {
  const CombineBody({required this.title, required this.summary, this.compatibleText, this.remoteUrl, this.secret, this.localPath});
  final String title;
  final String summary;
  final String? compatibleText;
  final String? remoteUrl;
  final String? secret;
  final String? localPath;
}

/// 引用回复元数据（存入消息扩展字段 msgQuote）
class QuoteRef {
  const QuoteRef({required this.msgId, required this.msgSender, required this.msgType, required this.msgPreview});
  final String msgId;
  final String msgSender;
  final MessageType msgType;
  final String msgPreview;
}

/// 单条消息的表情回应汇总
class ReactionItem {
  const ReactionItem({required this.reaction, required this.count, required this.isAddedBySelf, required this.userList});
  final String reaction;
  final int count;
  final bool isAddedBySelf;
  final List<String> userList;
}

/// 会话置顶消息信息
class PinnedMessageInfo {
  const PinnedMessageInfo({required this.messageId, required this.conversationId, required this.operatorId, required this.pinnedAt});
  final String messageId;
  final String conversationId;
  final String operatorId;
  final int pinnedAt;
}

/// 群话题信息
class ChatThreadInfo {
  const ChatThreadInfo({required this.threadId, required this.threadName, required this.parentId, required this.messageId, this.ownerId, required this.messageCount, required this.memberCount, required this.createdAt, this.lastMessagePreview, this.lastMessageFrom, this.lastMessageAt});
  final String threadId;
  final String threadName;
  final String parentId;
  final String messageId;
  final String? ownerId;
  final int messageCount;
  final int memberCount;
  final int createdAt;
  final String? lastMessagePreview;
  final String? lastMessageFrom;
  final int? lastMessageAt;
}

/// 消息翻译结果
class TranslationResult {
  const TranslationResult({required this.messageId, required this.languageCode, required this.translatedText});
  final String messageId;
  final String languageCode;
  final String translatedText;
}

/// 消息转发目标会话
class ForwardTarget {
  const ForwardTarget({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// auth.login 的输入
class AuthLoginInput {
  const AuthLoginInput({required this.userId});
  final String userId;
}

/// conversation.loadList 的输入
class ConversationLoadListInput {
  const ConversationLoadListInput({this.cursor});
  final String? cursor;
}

/// conversation.loadList 的输出
class ConversationLoadListOutput {
  const ConversationLoadListOutput({required this.items, this.nextCursor});
  final List<Conversation> items;
  final String? nextCursor;
}

/// conversation.delete 的输入
class ConversationDeleteInput {
  const ConversationDeleteInput({required this.conversationId, required this.type, required this.deleteMessages});
  final String conversationId;
  final ConversationType type;
  final bool deleteMessages;
}

/// conversation.clearMessages 的输入
class ConversationClearMessagesInput {
  const ConversationClearMessagesInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// conversation.markRead 的输入
class ConversationMarkReadInput {
  const ConversationMarkReadInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// conversation.setPinned 的输入
class ConversationSetPinnedInput {
  const ConversationSetPinnedInput({required this.conversationId, required this.type, required this.pinned});
  final String conversationId;
  final ConversationType type;
  final bool pinned;
}

/// conversation.setMuted 的输入
class ConversationSetMutedInput {
  const ConversationSetMutedInput({required this.conversationId, required this.type, required this.muted});
  final String conversationId;
  final ConversationType type;
  final bool muted;
}

/// message.send 的输入
class MessageSendInput {
  const MessageSendInput({required this.message});
  final Message message;
}

/// message.send 的输出
class MessageSendOutput {
  const MessageSendOutput({required this.message});
  final Message message;
}

/// message.resend 的输入
class MessageResendInput {
  const MessageResendInput({required this.messageId});
  final String messageId;
}

/// message.resend 的输出
class MessageResendOutput {
  const MessageResendOutput({required this.message});
  final Message message;
}

/// message.loadHistory 的输入
class MessageLoadHistoryInput {
  const MessageLoadHistoryInput({required this.conversationId, required this.type, this.beforeMessageId, required this.limit});
  final String conversationId;
  final ConversationType type;
  final String? beforeMessageId;
  final int limit;
}

/// message.loadHistory 的输出
class MessageLoadHistoryOutput {
  const MessageLoadHistoryOutput({required this.items});
  final List<Message> items;
}

/// message.recall 的输入
class MessageRecallInput {
  const MessageRecallInput({required this.messageId});
  final String messageId;
}

/// message.delete 的输入
class MessageDeleteInput {
  const MessageDeleteInput({required this.messageId});
  final String messageId;
}

/// message.sendReadAck 的输入
class MessageSendReadAckInput {
  const MessageSendReadAckInput({required this.conversationId, required this.messageId});
  final String conversationId;
  final String messageId;
}

/// message.downloadAttachment 的输入
class MessageDownloadAttachmentInput {
  const MessageDownloadAttachmentInput({required this.messageId});
  final String messageId;
}

/// message.downloadAttachment 的输出
class MessageDownloadAttachmentOutput {
  const MessageDownloadAttachmentOutput({required this.localPath});
  final String localPath;
}

/// message.edit 的输入
class MessageEditInput {
  const MessageEditInput({required this.messageId, required this.text});
  final String messageId;
  final String text;
}

/// message.edit 的输出
class MessageEditOutput {
  const MessageEditOutput({required this.message});
  final Message message;
}

/// message.pin 的输入
class MessagePinInput {
  const MessagePinInput({required this.messageId});
  final String messageId;
}

/// message.pin 的输出
class MessagePinOutput {
  const MessagePinOutput({required this.info});
  final PinnedMessageInfo info;
}

/// message.unpin 的输入
class MessageUnpinInput {
  const MessageUnpinInput({required this.messageId});
  final String messageId;
}

/// message.loadPinned 的输入
class MessageLoadPinnedInput {
  const MessageLoadPinnedInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// message.loadPinned 的输出
class MessageLoadPinnedOutput {
  const MessageLoadPinnedOutput({required this.items});
  final List<PinnedMessageInfo> items;
}

/// message.forward 的输入
class MessageForwardInput {
  const MessageForwardInput({required this.messageIds, required this.targets});
  final List<String> messageIds;
  final List<ForwardTarget> targets;
}

/// message.forward 的输出
class MessageForwardOutput {
  const MessageForwardOutput({required this.messages});
  final List<Message> messages;
}

/// message.forwardCombine 的输入
class MessageForwardCombineInput {
  const MessageForwardCombineInput({required this.messageIds, required this.targets, required this.title, required this.summary, this.compatibleText});
  final List<String> messageIds;
  final List<ForwardTarget> targets;
  final String title;
  final String summary;
  final String? compatibleText;
}

/// message.forwardCombine 的输出
class MessageForwardCombineOutput {
  const MessageForwardCombineOutput({required this.messages});
  final List<Message> messages;
}

/// message.downloadCombine 的输入
class MessageDownloadCombineInput {
  const MessageDownloadCombineInput({required this.messageId});
  final String messageId;
}

/// message.downloadCombine 的输出
class MessageDownloadCombineOutput {
  const MessageDownloadCombineOutput({required this.messages});
  final List<Message> messages;
}

/// message.report 的输入
class MessageReportInput {
  const MessageReportInput({required this.messageId, required this.tag, this.reason});
  final String messageId;
  final String tag;
  final String? reason;
}

/// message.reactionAdd 的输入
class MessageReactionAddInput {
  const MessageReactionAddInput({required this.messageId, required this.reaction});
  final String messageId;
  final String reaction;
}

/// message.reactionRemove 的输入
class MessageReactionRemoveInput {
  const MessageReactionRemoveInput({required this.messageId, required this.reaction});
  final String messageId;
  final String reaction;
}

/// message.reactionList 的输入
class MessageReactionListInput {
  const MessageReactionListInput({required this.messageIds, required this.type, this.groupId});
  final List<String> messageIds;
  final ConversationType type;
  final String? groupId;
}

/// message.reactionList 的输出
class MessageReactionListOutput {
  const MessageReactionListOutput({required this.items});
  final List<ReactionItem> items;
}

/// message.reactionDetail 的输入
class MessageReactionDetailInput {
  const MessageReactionDetailInput({required this.messageId, required this.reaction, this.cursor, required this.limit});
  final String messageId;
  final String reaction;
  final String? cursor;
  final int limit;
}

/// message.reactionDetail 的输出
class MessageReactionDetailOutput {
  const MessageReactionDetailOutput({required this.userIds, this.nextCursor});
  final List<String> userIds;
  final String? nextCursor;
}

/// message.translate 的输入
class MessageTranslateInput {
  const MessageTranslateInput({required this.messageId, required this.targetLanguages});
  final String messageId;
  final List<String> targetLanguages;
}

/// message.translate 的输出
class MessageTranslateOutput {
  const MessageTranslateOutput({required this.result});
  final TranslationResult result;
}

/// contact.loadList 的输出
class ContactLoadListOutput {
  const ContactLoadListOutput({required this.items});
  final List<User> items;
}

/// contact.searchUser 的输入
class ContactSearchUserInput {
  const ContactSearchUserInput({required this.keyword});
  final String keyword;
}

/// contact.searchUser 的输出
class ContactSearchUserOutput {
  const ContactSearchUserOutput({required this.items});
  final List<User> items;
}

/// contact.sendRequest 的输入
class ContactSendRequestInput {
  const ContactSendRequestInput({required this.userId, this.reason});
  final String userId;
  final String? reason;
}

/// contact.loadRequests 的输出
class ContactLoadRequestsOutput {
  const ContactLoadRequestsOutput({required this.items});
  final List<ContactRequest> items;
}

/// contact.acceptRequest 的输入
class ContactAcceptRequestInput {
  const ContactAcceptRequestInput({required this.userId});
  final String userId;
}

/// contact.declineRequest 的输入
class ContactDeclineRequestInput {
  const ContactDeclineRequestInput({required this.userId});
  final String userId;
}

/// contact.remove 的输入
class ContactRemoveInput {
  const ContactRemoveInput({required this.userId});
  final String userId;
}

/// group.loadJoined 的输入
class GroupLoadJoinedInput {
  const GroupLoadJoinedInput({this.cursor});
  final String? cursor;
}

/// group.loadJoined 的输出
class GroupLoadJoinedOutput {
  const GroupLoadJoinedOutput({required this.items, this.nextCursor});
  final List<Group> items;
  final String? nextCursor;
}

/// group.fetchInfo 的输入
class GroupFetchInfoInput {
  const GroupFetchInfoInput({required this.groupId});
  final String groupId;
}

/// group.fetchInfo 的输出
class GroupFetchInfoOutput {
  const GroupFetchInfoOutput({required this.group});
  final Group group;
}

/// group.create 的输入
class GroupCreateInput {
  const GroupCreateInput({required this.name, this.description, required this.memberIds, required this.allowMemberInvite});
  final String name;
  final String? description;
  final List<String> memberIds;
  final bool allowMemberInvite;
}

/// group.create 的输出
class GroupCreateOutput {
  const GroupCreateOutput({required this.groupId});
  final String groupId;
}

/// group.updateInfo 的输入
class GroupUpdateInfoInput {
  const GroupUpdateInfoInput({required this.groupId, this.name, this.description, this.announcement});
  final String groupId;
  final String? name;
  final String? description;
  final String? announcement;
}

/// group.loadMembers 的输入
class GroupLoadMembersInput {
  const GroupLoadMembersInput({required this.groupId, this.cursor});
  final String groupId;
  final String? cursor;
}

/// group.loadMembers 的输出
class GroupLoadMembersOutput {
  const GroupLoadMembersOutput({required this.items, this.nextCursor});
  final List<GroupMember> items;
  final String? nextCursor;
}

/// group.addMembers 的输入
class GroupAddMembersInput {
  const GroupAddMembersInput({required this.groupId, required this.userIds});
  final String groupId;
  final List<String> userIds;
}

/// group.removeMembers 的输入
class GroupRemoveMembersInput {
  const GroupRemoveMembersInput({required this.groupId, required this.userIds});
  final String groupId;
  final List<String> userIds;
}

/// group.setAdmin 的输入
class GroupSetAdminInput {
  const GroupSetAdminInput({required this.groupId, required this.userId, required this.admin});
  final String groupId;
  final String userId;
  final bool admin;
}

/// group.leave 的输入
class GroupLeaveInput {
  const GroupLeaveInput({required this.groupId});
  final String groupId;
}

/// group.destroy 的输入
class GroupDestroyInput {
  const GroupDestroyInput({required this.groupId});
  final String groupId;
}

/// group.transferOwner 的输入
class GroupTransferOwnerInput {
  const GroupTransferOwnerInput({required this.groupId, required this.newOwnerId});
  final String groupId;
  final String newOwnerId;
}

/// thread.create 的输入
class ThreadCreateInput {
  const ThreadCreateInput({required this.groupId, required this.messageId, required this.name});
  final String groupId;
  final String messageId;
  final String name;
}

/// thread.create 的输出
class ThreadCreateOutput {
  const ThreadCreateOutput({required this.thread});
  final ChatThreadInfo thread;
}

/// thread.loadList 的输入
class ThreadLoadListInput {
  const ThreadLoadListInput({required this.groupId, this.cursor, required this.limit});
  final String groupId;
  final String? cursor;
  final int limit;
}

/// thread.loadList 的输出
class ThreadLoadListOutput {
  const ThreadLoadListOutput({required this.items, this.nextCursor});
  final List<ChatThreadInfo> items;
  final String? nextCursor;
}

/// thread.fetchDetail 的输入
class ThreadFetchDetailInput {
  const ThreadFetchDetailInput({required this.threadId});
  final String threadId;
}

/// thread.fetchDetail 的输出
class ThreadFetchDetailOutput {
  const ThreadFetchDetailOutput({required this.thread});
  final ChatThreadInfo thread;
}

/// thread.updateName 的输入
class ThreadUpdateNameInput {
  const ThreadUpdateNameInput({required this.threadId, required this.name});
  final String threadId;
  final String name;
}

/// thread.leave 的输入
class ThreadLeaveInput {
  const ThreadLeaveInput({required this.threadId});
  final String threadId;
}

/// thread.destroy 的输入
class ThreadDestroyInput {
  const ThreadDestroyInput({required this.threadId});
  final String threadId;
}

/// members.select 的输入
class MembersSelectInput {
  const MembersSelectInput({required this.source, this.groupId, required this.preselected, required this.excluded, required this.min, required this.max});
  final CandidateSource source;
  final String? groupId;
  final List<String> preselected;
  final List<String> excluded;
  final int min;
  final int max;
}

/// members.select 的输出
class MembersSelectOutput {
  const MembersSelectOutput({required this.userIds});
  final List<String> userIds;
}

/// contact.pick 的输入
class ContactPickInput {
  const ContactPickInput({required this.source, this.groupId});
  final CandidateSource source;
  final String? groupId;
}

/// contact.pick 的输出
class ContactPickOutput {
  const ContactPickOutput({required this.userId});
  final String userId;
}

/// media.pickImage 的输入
class MediaPickImageInput {
  const MediaPickImageInput({required this.maxCount});
  final int maxCount;
}

/// media.pickImage 的输出
class MediaPickImageOutput {
  const MediaPickImageOutput({required this.files});
  final List<MediaFile> files;
}

/// media.pickVideo 的输出
class MediaPickVideoOutput {
  const MediaPickVideoOutput({required this.file});
  final MediaFile file;
}

/// media.capture 的输入
class MediaCaptureInput {
  const MediaCaptureInput({required this.mode});
  final CaptureMode mode;
}

/// media.capture 的输出
class MediaCaptureOutput {
  const MediaCaptureOutput({required this.file});
  final MediaFile file;
}

/// file.pick 的输出
class FilePickOutput {
  const FilePickOutput({required this.file});
  final MediaFile file;
}

/// location.pick 的输出
class LocationPickOutput {
  const LocationPickOutput({required this.location});
  final Location location;
}

/// location.view 的输入
class LocationViewInput {
  const LocationViewInput({required this.location, required this.messageId});
  final Location location;
  final String messageId;
}

/// voice.record 的输入
class VoiceRecordInput {
  const VoiceRecordInput({required this.maxDurationMs});
  final int maxDurationMs;
}

/// voice.record 的输出
class VoiceRecordOutput {
  const VoiceRecordOutput({required this.file});
  final MediaFile file;
}

/// dialog.confirm 的输入
class DialogConfirmInput {
  const DialogConfirmInput({required this.title, this.message, this.confirmText, required this.destructive});
  final String title;
  final String? message;
  final String? confirmText;
  final bool destructive;
}

/// dialog.confirm 的输出
class DialogConfirmOutput {
  const DialogConfirmOutput({required this.confirmed});
  final bool confirmed;
}

/// contact.addFlow 的输入
class ContactAddFlowInput {
  const ContactAddFlowInput({required this.userId});
  final String userId;
}

/// contact.addFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class ContactAddFlowData {
  const ContactAddFlowData({required this.userId, this.reason, this.extra});
  final String userId;
  final String? reason;
  final Map<String, String>? extra;
}

/// contact.removeFlow 的输入
class ContactRemoveFlowInput {
  const ContactRemoveFlowInput({required this.userId});
  final String userId;
}

/// contact.removeFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class ContactRemoveFlowData {
  const ContactRemoveFlowData({required this.userId, this.extra});
  final String userId;
  final Map<String, String>? extra;
}

/// conversation.deleteFlow 的输入
class ConversationDeleteFlowInput {
  const ConversationDeleteFlowInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// conversation.deleteFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class ConversationDeleteFlowData {
  const ConversationDeleteFlowData({required this.conversationId, required this.type, this.extra});
  final String conversationId;
  final ConversationType type;
  final Map<String, String>? extra;
}

/// group.createFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class GroupCreateFlowData {
  const GroupCreateFlowData({required this.memberIds, this.name, this.description, required this.allowMemberInvite, this.groupId, this.extra});
  final List<String> memberIds;
  final String? name;
  final String? description;
  final bool allowMemberInvite;
  final String? groupId;
  final Map<String, String>? extra;
}

/// group.createFlow 的输出
class GroupCreateFlowOutput {
  const GroupCreateFlowOutput({required this.groupId});
  final String groupId;
}

/// group.inviteFlow 的输入
class GroupInviteFlowInput {
  const GroupInviteFlowInput({required this.groupId});
  final String groupId;
}

/// group.inviteFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class GroupInviteFlowData {
  const GroupInviteFlowData({required this.groupId, required this.userIds, this.extra});
  final String groupId;
  final List<String> userIds;
  final Map<String, String>? extra;
}

/// group.kickFlow 的输入
class GroupKickFlowInput {
  const GroupKickFlowInput({required this.groupId});
  final String groupId;
}

/// group.kickFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class GroupKickFlowData {
  const GroupKickFlowData({required this.groupId, required this.userIds, this.extra});
  final String groupId;
  final List<String> userIds;
  final Map<String, String>? extra;
}

/// group.leaveFlow 的输入
class GroupLeaveFlowInput {
  const GroupLeaveFlowInput({required this.groupId});
  final String groupId;
}

/// group.leaveFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class GroupLeaveFlowData {
  const GroupLeaveFlowData({required this.groupId, this.extra});
  final String groupId;
  final Map<String, String>? extra;
}

/// group.destroyFlow 的输入
class GroupDestroyFlowInput {
  const GroupDestroyFlowInput({required this.groupId});
  final String groupId;
}

/// group.destroyFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class GroupDestroyFlowData {
  const GroupDestroyFlowData({required this.groupId, this.extra});
  final String groupId;
  final Map<String, String>? extra;
}

/// group.transferFlow 的输入
class GroupTransferFlowInput {
  const GroupTransferFlowInput({required this.groupId});
  final String groupId;
}

/// group.transferFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class GroupTransferFlowData {
  const GroupTransferFlowData({required this.groupId, this.newOwnerId, this.extra});
  final String groupId;
  final String? newOwnerId;
  final Map<String, String>? extra;
}

/// message.sendImageFlow 的输入
class MessageSendImageFlowInput {
  const MessageSendImageFlowInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// message.sendImageFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageSendImageFlowData {
  const MessageSendImageFlowData({required this.conversationId, required this.type, required this.files, this.extra});
  final String conversationId;
  final ConversationType type;
  final List<MediaFile> files;
  final Map<String, String>? extra;
}

/// message.sendVideoFlow 的输入
class MessageSendVideoFlowInput {
  const MessageSendVideoFlowInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// message.sendVideoFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageSendVideoFlowData {
  const MessageSendVideoFlowData({required this.conversationId, required this.type, this.file, this.extra});
  final String conversationId;
  final ConversationType type;
  final MediaFile? file;
  final Map<String, String>? extra;
}

/// message.sendCaptureFlow 的输入
class MessageSendCaptureFlowInput {
  const MessageSendCaptureFlowInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// message.sendCaptureFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageSendCaptureFlowData {
  const MessageSendCaptureFlowData({required this.conversationId, required this.type, this.file, this.extra});
  final String conversationId;
  final ConversationType type;
  final MediaFile? file;
  final Map<String, String>? extra;
}

/// message.sendFileFlow 的输入
class MessageSendFileFlowInput {
  const MessageSendFileFlowInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// message.sendFileFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageSendFileFlowData {
  const MessageSendFileFlowData({required this.conversationId, required this.type, this.file, this.extra});
  final String conversationId;
  final ConversationType type;
  final MediaFile? file;
  final Map<String, String>? extra;
}

/// message.sendLocationFlow 的输入
class MessageSendLocationFlowInput {
  const MessageSendLocationFlowInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// message.sendLocationFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageSendLocationFlowData {
  const MessageSendLocationFlowData({required this.conversationId, required this.type, this.location, this.extra});
  final String conversationId;
  final ConversationType type;
  final Location? location;
  final Map<String, String>? extra;
}

/// message.sendCardFlow 的输入
class MessageSendCardFlowInput {
  const MessageSendCardFlowInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// message.sendCardFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageSendCardFlowData {
  const MessageSendCardFlowData({required this.conversationId, required this.type, this.userId, this.extra});
  final String conversationId;
  final ConversationType type;
  final String? userId;
  final Map<String, String>? extra;
}

/// message.sendVoiceFlow 的输入
class MessageSendVoiceFlowInput {
  const MessageSendVoiceFlowInput({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// message.sendVoiceFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageSendVoiceFlowData {
  const MessageSendVoiceFlowData({required this.conversationId, required this.type, this.file, this.extra});
  final String conversationId;
  final ConversationType type;
  final MediaFile? file;
  final Map<String, String>? extra;
}

/// message.recallFlow 的输入
class MessageRecallFlowInput {
  const MessageRecallFlowInput({required this.messageId});
  final String messageId;
}

/// message.recallFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageRecallFlowData {
  const MessageRecallFlowData({required this.messageId, this.extra});
  final String messageId;
  final Map<String, String>? extra;
}

/// message.forwardFlow 的输入
class MessageForwardFlowInput {
  const MessageForwardFlowInput({required this.messageIds});
  final List<String> messageIds;
}

/// message.forwardFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageForwardFlowData {
  const MessageForwardFlowData({required this.messageIds, required this.targets, this.extra});
  final List<String> messageIds;
  final List<ForwardTarget> targets;
  final Map<String, String>? extra;
}

/// message.forwardCombineFlow 的输入
class MessageForwardCombineFlowInput {
  const MessageForwardCombineFlowInput({required this.messageIds, required this.title, required this.summary});
  final List<String> messageIds;
  final String title;
  final String summary;
}

/// message.forwardCombineFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageForwardCombineFlowData {
  const MessageForwardCombineFlowData({required this.messageIds, required this.title, required this.summary, required this.targets, this.extra});
  final List<String> messageIds;
  final String title;
  final String summary;
  final List<ForwardTarget> targets;
  final Map<String, String>? extra;
}

/// message.reportFlow 的输入
class MessageReportFlowInput {
  const MessageReportFlowInput({required this.messageId});
  final String messageId;
}

/// message.reportFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class MessageReportFlowData {
  const MessageReportFlowData({required this.messageId, this.tag, this.reason, this.extra});
  final String messageId;
  final String? tag;
  final String? reason;
  final Map<String, String>? extra;
}

/// thread.createFlow 的输入
class ThreadCreateFlowInput {
  const ThreadCreateFlowInput({required this.groupId, required this.messageId});
  final String groupId;
  final String messageId;
}

/// thread.createFlow 的会话数据（ctx.data）；extra 是宿主自定义数据
class ThreadCreateFlowData {
  const ThreadCreateFlowData({required this.groupId, required this.messageId, this.name, this.threadId, this.extra});
  final String groupId;
  final String messageId;
  final String? name;
  final String? threadId;
  final Map<String, String>? extra;
}

/// thread.createFlow 的输出
class ThreadCreateFlowOutput {
  const ThreadCreateFlowOutput({required this.threadId});
  final String threadId;
}

/// conversation.tap 的载荷
class ConversationTapPayload {
  const ConversationTapPayload({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// conversation.longPress 的载荷
class ConversationLongPressPayload {
  const ConversationLongPressPayload({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// contact.tap 的载荷
class ContactTapPayload {
  const ContactTapPayload({required this.userId});
  final String userId;
}

/// contactRequest.tap 的载荷
class ContactRequestTapPayload {
  const ContactRequestTapPayload({required this.userId});
  final String userId;
}

/// groupMember.tap 的载荷
class GroupMemberTapPayload {
  const GroupMemberTapPayload({required this.groupId, required this.userId});
  final String groupId;
  final String userId;
}

/// groupMember.longPress 的载荷
class GroupMemberLongPressPayload {
  const GroupMemberLongPressPayload({required this.groupId, required this.userId});
  final String groupId;
  final String userId;
}

/// groupMember.viewProfile 的载荷
class GroupMemberViewProfilePayload {
  const GroupMemberViewProfilePayload({required this.groupId, required this.userId});
  final String groupId;
  final String userId;
}

/// message.avatarTap 的载荷
class MessageAvatarTapPayload {
  const MessageAvatarTapPayload({required this.conversationId, required this.userId});
  final String conversationId;
  final String userId;
}

/// message.tap 的载荷
class MessageTapPayload {
  const MessageTapPayload({required this.messageId});
  final String messageId;
}

/// message.longPress 的载荷
class MessageLongPressPayload {
  const MessageLongPressPayload({required this.messageId});
  final String messageId;
}

/// chat.infoTap 的载荷
class ChatInfoTapPayload {
  const ChatInfoTapPayload({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// userProfile.addContact 的载荷
class UserProfileAddContactPayload {
  const UserProfileAddContactPayload({required this.userId});
  final String userId;
}

/// userProfile.sendMessage 的载荷
class UserProfileSendMessagePayload {
  const UserProfileSendMessagePayload({required this.userId});
  final String userId;
}

/// groupDetail.membersTap 的载荷
class GroupDetailMembersTapPayload {
  const GroupDetailMembersTapPayload({required this.groupId});
  final String groupId;
}

/// composer.plusAction 的载荷
class ComposerPlusActionPayload {
  const ComposerPlusActionPayload({required this.actionId, required this.conversationId, required this.type});
  final String actionId;
  final String conversationId;
  final ConversationType type;
}

/// newChat.contactTap 的载荷
class NewChatContactTapPayload {
  const NewChatContactTapPayload({required this.userId});
  final String userId;
}

/// message.quoteTap 的载荷
class MessageQuoteTapPayload {
  const MessageQuoteTapPayload({required this.conversationId, required this.messageId, required this.quotedMessageId});
  final String conversationId;
  final String messageId;
  final String quotedMessageId;
}

/// message.combineTap 的载荷
class MessageCombineTapPayload {
  const MessageCombineTapPayload({required this.messageId});
  final String messageId;
}

/// message.threadTap 的载荷
class MessageThreadTapPayload {
  const MessageThreadTapPayload({required this.groupId, required this.threadId, required this.messageId});
  final String groupId;
  final String threadId;
  final String messageId;
}

/// chat.pinnedBannerTap 的载荷
class ChatPinnedBannerTapPayload {
  const ChatPinnedBannerTapPayload({required this.conversationId, required this.type});
  final String conversationId;
  final ConversationType type;
}

/// groupDetail.threadsTap 的载荷
class GroupDetailThreadsTapPayload {
  const GroupDetailThreadsTapPayload({required this.groupId});
  final String groupId;
}

/// flow.completed 的载荷
class FlowCompletedPayload {
  const FlowCompletedPayload({required this.flow, required this.sessionId});
  final String flow;
  final String sessionId;
}

/// flow.cancelled 的载荷
class FlowCancelledPayload {
  const FlowCancelledPayload({required this.flow, required this.sessionId});
  final String flow;
  final String sessionId;
}

/// flow.failed 的载荷
class FlowFailedPayload {
  const FlowFailedPayload({required this.flow, required this.sessionId, required this.errorCode, this.errorMessage});
  final String flow;
  final String sessionId;
  final String errorCode;
  final String? errorMessage;
}

/// op.started 的载荷
class OpStartedPayload {
  const OpStartedPayload({required this.op});
  final String op;
}

/// op.finished 的载荷
class OpFinishedPayload {
  const OpFinishedPayload({required this.op, this.errorCode});
  final String op;
  final String? errorCode;
}

/// feature.unavailable 的载荷
class FeatureUnavailablePayload {
  const FeatureUnavailablePayload({required this.feature});
  final String feature;
}

/// feature.custom 的载荷
class FeatureCustomPayload {
  const FeatureCustomPayload({required this.actionId});
  final String actionId;
}

/// permission.denied 的载荷
class PermissionDeniedPayload {
  const PermissionDeniedPayload({required this.permission});
  final PermissionKind permission;
}

/// feedback 的载荷
class FeedbackPayload {
  const FeedbackPayload({required this.kind, required this.messageKey});
  final String kind;
  final String messageKey;
}

/// connection.changed 的载荷
class ConnectionChangedPayload {
  const ConnectionChangedPayload({required this.state});
  final ConnectionState state;
}

/// message.edited 的载荷
class MessageEditedPayload {
  const MessageEditedPayload({required this.conversationId, required this.messageId, required this.text, required this.editedAt});
  final String conversationId;
  final String messageId;
  final String text;
  final int editedAt;
}

/// message.pinnedChanged 的载荷
class MessagePinnedChangedPayload {
  const MessagePinnedChangedPayload({required this.conversationId, required this.messageId, required this.pinned, required this.operatorId, required this.timestamp});
  final String conversationId;
  final String messageId;
  final bool pinned;
  final String operatorId;
  final int timestamp;
}

/// message.reactionChanged 的载荷
class MessageReactionChangedPayload {
  const MessageReactionChangedPayload({required this.conversationId, required this.messageId, required this.reactions});
  final String conversationId;
  final String messageId;
  final List<ReactionItem> reactions;
}

/// thread.changed 的载荷
class ThreadChangedPayload {
  const ThreadChangedPayload({required this.groupId, required this.threadId, required this.eventType});
  final String groupId;
  final String threadId;
  final String eventType;
}

abstract final class Ops {
  static const authLogin = Op<AuthLoginInput, void>('auth.login');
  static const authLogout = Op<void, void>('auth.logout');
  static const conversationLoadList = Op<ConversationLoadListInput, ConversationLoadListOutput>('conversation.loadList');
  static const conversationDelete = Op<ConversationDeleteInput, void>('conversation.delete');
  static const conversationClearMessages = Op<ConversationClearMessagesInput, void>('conversation.clearMessages');
  static const conversationMarkRead = Op<ConversationMarkReadInput, void>('conversation.markRead');
  static const conversationSetPinned = Op<ConversationSetPinnedInput, void>('conversation.setPinned');
  static const conversationSetMuted = Op<ConversationSetMutedInput, void>('conversation.setMuted');
  static const messageSend = Op<MessageSendInput, MessageSendOutput>('message.send');
  static const messageResend = Op<MessageResendInput, MessageResendOutput>('message.resend');
  static const messageLoadHistory = Op<MessageLoadHistoryInput, MessageLoadHistoryOutput>('message.loadHistory');
  static const messageRecall = Op<MessageRecallInput, void>('message.recall');
  static const messageDelete = Op<MessageDeleteInput, void>('message.delete');
  static const messageSendReadAck = Op<MessageSendReadAckInput, void>('message.sendReadAck');
  static const messageDownloadAttachment = Op<MessageDownloadAttachmentInput, MessageDownloadAttachmentOutput>('message.downloadAttachment');
  static const messageEdit = Op<MessageEditInput, MessageEditOutput>('message.edit');
  static const messagePin = Op<MessagePinInput, MessagePinOutput>('message.pin');
  static const messageUnpin = Op<MessageUnpinInput, void>('message.unpin');
  static const messageLoadPinned = Op<MessageLoadPinnedInput, MessageLoadPinnedOutput>('message.loadPinned');
  static const messageForward = Op<MessageForwardInput, MessageForwardOutput>('message.forward');
  static const messageForwardCombine = Op<MessageForwardCombineInput, MessageForwardCombineOutput>('message.forwardCombine');
  static const messageDownloadCombine = Op<MessageDownloadCombineInput, MessageDownloadCombineOutput>('message.downloadCombine');
  static const messageReport = Op<MessageReportInput, void>('message.report');
  static const messageReactionAdd = Op<MessageReactionAddInput, void>('message.reactionAdd');
  static const messageReactionRemove = Op<MessageReactionRemoveInput, void>('message.reactionRemove');
  static const messageReactionList = Op<MessageReactionListInput, MessageReactionListOutput>('message.reactionList');
  static const messageReactionDetail = Op<MessageReactionDetailInput, MessageReactionDetailOutput>('message.reactionDetail');
  static const messageTranslate = Op<MessageTranslateInput, MessageTranslateOutput>('message.translate');
  static const contactLoadList = Op<void, ContactLoadListOutput>('contact.loadList');
  static const contactSearchUser = Op<ContactSearchUserInput, ContactSearchUserOutput>('contact.searchUser');
  static const contactSendRequest = Op<ContactSendRequestInput, void>('contact.sendRequest');
  static const contactLoadRequests = Op<void, ContactLoadRequestsOutput>('contact.loadRequests');
  static const contactAcceptRequest = Op<ContactAcceptRequestInput, void>('contact.acceptRequest');
  static const contactDeclineRequest = Op<ContactDeclineRequestInput, void>('contact.declineRequest');
  static const contactRemove = Op<ContactRemoveInput, void>('contact.remove');
  static const groupLoadJoined = Op<GroupLoadJoinedInput, GroupLoadJoinedOutput>('group.loadJoined');
  static const groupFetchInfo = Op<GroupFetchInfoInput, GroupFetchInfoOutput>('group.fetchInfo');
  static const groupCreate = Op<GroupCreateInput, GroupCreateOutput>('group.create');
  static const groupUpdateInfo = Op<GroupUpdateInfoInput, void>('group.updateInfo');
  static const groupLoadMembers = Op<GroupLoadMembersInput, GroupLoadMembersOutput>('group.loadMembers');
  static const groupAddMembers = Op<GroupAddMembersInput, void>('group.addMembers');
  static const groupRemoveMembers = Op<GroupRemoveMembersInput, void>('group.removeMembers');
  static const groupSetAdmin = Op<GroupSetAdminInput, void>('group.setAdmin');
  static const groupLeave = Op<GroupLeaveInput, void>('group.leave');
  static const groupDestroy = Op<GroupDestroyInput, void>('group.destroy');
  static const groupTransferOwner = Op<GroupTransferOwnerInput, void>('group.transferOwner');
  static const threadCreate = Op<ThreadCreateInput, ThreadCreateOutput>('thread.create');
  static const threadLoadList = Op<ThreadLoadListInput, ThreadLoadListOutput>('thread.loadList');
  static const threadFetchDetail = Op<ThreadFetchDetailInput, ThreadFetchDetailOutput>('thread.fetchDetail');
  static const threadUpdateName = Op<ThreadUpdateNameInput, void>('thread.updateName');
  static const threadLeave = Op<ThreadLeaveInput, void>('thread.leave');
  static const threadDestroy = Op<ThreadDestroyInput, void>('thread.destroy');
  static const membersSelect = Op<MembersSelectInput, MembersSelectOutput>('members.select');
  static const contactPick = Op<ContactPickInput, ContactPickOutput>('contact.pick');
  static const mediaPickImage = Op<MediaPickImageInput, MediaPickImageOutput>('media.pickImage');
  static const mediaPickVideo = Op<void, MediaPickVideoOutput>('media.pickVideo');
  static const mediaCapture = Op<MediaCaptureInput, MediaCaptureOutput>('media.capture');
  static const filePick = Op<void, FilePickOutput>('file.pick');
  static const locationPick = Op<void, LocationPickOutput>('location.pick');
  static const locationView = Op<LocationViewInput, void>('location.view');
  static const voiceRecord = Op<VoiceRecordInput, VoiceRecordOutput>('voice.record');
  static const dialogConfirm = Op<DialogConfirmInput, DialogConfirmOutput>('dialog.confirm');
  static const contactAddFlow = Op<ContactAddFlowInput, void>('contact.addFlow');
  static const contactRemoveFlow = Op<ContactRemoveFlowInput, void>('contact.removeFlow');
  static const conversationDeleteFlow = Op<ConversationDeleteFlowInput, void>('conversation.deleteFlow');
  static const groupCreateFlow = Op<void, GroupCreateFlowOutput>('group.createFlow');
  static const groupInviteFlow = Op<GroupInviteFlowInput, void>('group.inviteFlow');
  static const groupKickFlow = Op<GroupKickFlowInput, void>('group.kickFlow');
  static const groupLeaveFlow = Op<GroupLeaveFlowInput, void>('group.leaveFlow');
  static const groupDestroyFlow = Op<GroupDestroyFlowInput, void>('group.destroyFlow');
  static const groupTransferFlow = Op<GroupTransferFlowInput, void>('group.transferFlow');
  static const messageSendImageFlow = Op<MessageSendImageFlowInput, void>('message.sendImageFlow');
  static const messageSendVideoFlow = Op<MessageSendVideoFlowInput, void>('message.sendVideoFlow');
  static const messageSendCaptureFlow = Op<MessageSendCaptureFlowInput, void>('message.sendCaptureFlow');
  static const messageSendFileFlow = Op<MessageSendFileFlowInput, void>('message.sendFileFlow');
  static const messageSendLocationFlow = Op<MessageSendLocationFlowInput, void>('message.sendLocationFlow');
  static const messageSendCardFlow = Op<MessageSendCardFlowInput, void>('message.sendCardFlow');
  static const messageSendVoiceFlow = Op<MessageSendVoiceFlowInput, void>('message.sendVoiceFlow');
  static const messageRecallFlow = Op<MessageRecallFlowInput, void>('message.recallFlow');
  static const messageForwardFlow = Op<MessageForwardFlowInput, void>('message.forwardFlow');
  static const messageForwardCombineFlow = Op<MessageForwardCombineFlowInput, void>('message.forwardCombineFlow');
  static const messageReportFlow = Op<MessageReportFlowInput, void>('message.reportFlow');
  static const threadCreateFlow = Op<ThreadCreateFlowInput, ThreadCreateFlowOutput>('thread.createFlow');
}

abstract final class Intents {
  static const conversationTap = Intent<ConversationTapPayload>('conversation.tap');
  static const conversationLongPress = Intent<ConversationLongPressPayload>('conversation.longPress');
  static const contactTap = Intent<ContactTapPayload>('contact.tap');
  static const contactRequestTap = Intent<ContactRequestTapPayload>('contactRequest.tap');
  static const groupMemberTap = Intent<GroupMemberTapPayload>('groupMember.tap');
  static const groupMemberLongPress = Intent<GroupMemberLongPressPayload>('groupMember.longPress');
  static const groupMemberViewProfile = Intent<GroupMemberViewProfilePayload>('groupMember.viewProfile');
  static const messageAvatarTap = Intent<MessageAvatarTapPayload>('message.avatarTap');
  static const messageTap = Intent<MessageTapPayload>('message.tap');
  static const messageLongPress = Intent<MessageLongPressPayload>('message.longPress');
  static const chatInfoTap = Intent<ChatInfoTapPayload>('chat.infoTap');
  static const userProfileAddContact = Intent<UserProfileAddContactPayload>('userProfile.addContact');
  static const userProfileSendMessage = Intent<UserProfileSendMessagePayload>('userProfile.sendMessage');
  static const groupDetailMembersTap = Intent<GroupDetailMembersTapPayload>('groupDetail.membersTap');
  static const composerPlusAction = Intent<ComposerPlusActionPayload>('composer.plusAction');
  static const contactsAddTap = Intent<void>('contacts.addTap');
  static const contactListRequestsTap = Intent<void>('contactList.requestsTap');
  static const contactListGroupsTap = Intent<void>('contactList.groupsTap');
  static const conversationsCreateGroupTap = Intent<void>('conversations.createGroupTap');
  static const conversationsNewChatTap = Intent<void>('conversations.newChatTap');
  static const newChatContactTap = Intent<NewChatContactTapPayload>('newChat.contactTap');
  static const newChatCreateGroupTap = Intent<void>('newChat.createGroupTap');
  static const messageQuoteTap = Intent<MessageQuoteTapPayload>('message.quoteTap');
  static const messageCombineTap = Intent<MessageCombineTapPayload>('message.combineTap');
  static const messageThreadTap = Intent<MessageThreadTapPayload>('message.threadTap');
  static const chatPinnedBannerTap = Intent<ChatPinnedBannerTapPayload>('chat.pinnedBannerTap');
  static const groupDetailThreadsTap = Intent<GroupDetailThreadsTapPayload>('groupDetail.threadsTap');
}

abstract final class PageIds {
  /// 会话列表
  static const conversationList = 'conversationList';
  /// 聊天页（单聊、群聊）
  static const chat = 'chat';
  /// 发起聊天：选择联系人或搜索用户 ID，可新建群聊
  static const newChat = 'newChat';
  /// 通讯录
  static const contactList = 'contactList';
  /// 好友申请列表
  static const contactRequestList = 'contactRequestList';
  /// 用户资料
  static const userProfile = 'userProfile';
  /// 群详情
  static const groupDetail = 'groupDetail';
  /// 群成员列表
  static const groupMemberList = 'groupMemberList';
  /// 群列表
  static const groupList = 'groupList';
  /// 选择成员
  static const memberSelect = 'memberSelect';
  /// 选择联系人（单选）
  static const contactPick = 'contactPick';
  /// 填写好友申请附言
  static const requestCompose = 'requestCompose';
  /// 填写群名称和简介
  static const groupInfoForm = 'groupInfoForm';
  /// 示例位置页
  static const locationExample = 'locationExample';
  /// 按住说话浮层
  static const voiceRecorder = 'voiceRecorder';
  /// 确认框
  static const confirmDialog = 'confirmDialog';
  /// 合并转发聊天记录详情
  static const combineDetail = 'combineDetail';
  /// 会话置顶消息列表
  static const pinnedMessages = 'pinnedMessages';
  /// 选择举报原因并填写说明
  static const reportMessage = 'reportMessage';
  /// 群话题列表
  static const threadList = 'threadList';
  /// 群话题聊天页
  static const threadChat = 'threadChat';
  /// 选择转发目标会话（联系人或群组）
  static const forwardTarget = 'forwardTarget';
}

abstract final class EventNames {
  /// 另带流程输出
  static const flowCompleted = 'flow.completed';
  static const flowCancelled = 'flow.cancelled';
  static const flowFailed = 'flow.failed';
  /// 另带输入
  static const opStarted = 'op.started';
  /// 另带输出
  static const opFinished = 'op.finished';
  /// 后续期入口被点击
  static const featureUnavailable = 'feature.unavailable';
  /// kit 内置占位行为被触发，另带当前页面上下文
  static const featureCustom = 'feature.custom';
  static const permissionDenied = 'permission.denied';
  /// kit 不直接弹 toast，由宿主处理
  static const feedback = 'feedback';
  static const connectionChanged = 'connection.changed';
  /// kit 会先尝试通过 tokenProvider 续期
  static const authTokenWillExpire = 'auth.tokenWillExpire';
  static const authTokenExpired = 'auth.tokenExpired';
  /// 消息内容被编辑
  static const messageEdited = 'message.edited';
  /// 消息置顶状态变更
  static const messagePinnedChanged = 'message.pinnedChanged';
  /// 消息表情回应变更
  static const messageReactionChanged = 'message.reactionChanged';
  /// 群话题创建、更新、解散或成员变更
  static const threadChanged = 'thread.changed';
}

abstract final class FeatureIds {
  /// 转发
  static const messageForward = 'message.forward';
  /// 多选
  static const messageMultiSelect = 'message.multiSelect';
  /// 表情回应
  static const messageReaction = 'message.reaction';
  /// 翻译
  static const messageTranslate = 'message.translate';
  /// 消息置顶
  static const messagePin = 'message.pin';
  /// 编辑
  static const messageEdit = 'message.edit';
  /// 举报
  static const messageReport = 'message.report';
  /// 话题
  static const messageThread = 'message.thread';
  /// 快捷回复
  static const quickReply = 'quickReply';
  /// 语音通话
  static const callAudio = 'call.audio';
  /// 视频通话
  static const callVideo = 'call.video';
  /// 语音转文字
  static const messageVoiceToText = 'message.voiceToText';
}

abstract final class SlotIds {
  /// 气泡上方
  static const messageBubbleTop = 'message.bubbleTop';
  /// 气泡下方（如表情回应）
  static const messageBubbleBottom = 'message.bubbleBottom';
  /// 消息状态区域
  static const messageStatus = 'message.status';
  /// 输入框上方（如引用预览）
  static const composerTop = 'composer.top';
  /// 输入框下方
  static const composerBottom = 'composer.bottom';
  /// 会话列表项右侧
  static const conversationItemTrailing = 'conversation.itemTrailing';
  /// 聊天页顶部横幅
  static const chatBanner = 'chat.banner';
}

abstract final class ActionListIds {
  /// 加号面板，网格分页，默认每行 4 个、每页 2 行
  static const composerPlus = 'composer.plus';
  /// 消息长按菜单
  static const messageLongPress = 'message.longPress';
  /// 会话长按菜单
  static const conversationLongPress = 'conversation.longPress';
  /// 会话侧滑（移动端）
  static const conversationSwipe = 'conversation.swipe';
  /// 聊天页标题栏
  static const chatHeaderActions = 'chat.headerActions';
  /// 用户资料页操作
  static const userProfileActions = 'userProfile.actions';
  /// 群详情页操作
  static const groupDetailActions = 'groupDetail.actions';
  /// 群成员操作面板
  static const groupMemberActions = 'groupMember.actions';
}

abstract final class MessageTypeIds {
  /// 文字
  static const text = 'text';
  /// 图片
  static const image = 'image';
  /// 语音
  static const voice = 'voice';
  /// 视频
  static const video = 'video';
  /// 文件
  static const file = 'file';
  /// 位置，消息体为 latitude、longitude、address、buildingName，扩展字段 coordType = gcj02，可选 thumbnailUrl
  static const location = 'location';
  /// 名片
  static const userCard = 'userCard';
  /// 合并转发消息，预览为 [聊天记录]
  static const combine = 'combine';
}

abstract final class BuiltinPluginIds {
  /// 示例位置页、默认位置气泡、location.view 提示；可被地图插件替换
  static const location = 'builtin.location';
  /// 名片消息的选择、发送和气泡
  static const card = 'builtin.card';
  /// 文件消息的选择、发送、气泡和打开
  static const file = 'builtin.file';
  /// 图片、视频、拍摄的选择、发送和气泡
  static const media = 'builtin.media';
  /// 录音、发送、语音气泡和播放
  static const voice = 'builtin.voice';
  /// 消息引用回复：输入框引用预览条、气泡内引用块、点击回跳原消息
  static const quote = 'builtin.quote';
  /// 消息编辑：已发文本消息编辑与“已编辑”角标展示
  static const edit = 'builtin.edit';
  /// 消息置顶：聊天页顶部置顶横幅、置顶/取消置顶与置顶消息列表
  static const pin = 'builtin.pin';
  /// 消息转发与多选：单条转发、多选工具栏、逐条/合并转发与聊天记录详情页
  static const forward = 'builtin.forward';
  /// 消息举报：举报原因选择弹窗与提交举报
  static const report = 'builtin.report';
}

abstract final class FlowNames {
  /// 填写申请附言后发送
  static const contactAddFlow = 'contact.addFlow';
  static const contactRemoveFlow = 'contact.removeFlow';
  static const conversationDeleteFlow = 'conversation.deleteFlow';
  /// create 调用 group.create；openChat 打开新群的聊天页
  static const groupCreateFlow = 'group.createFlow';
  /// 候选为联系人，排除已在群内的成员
  static const groupInviteFlow = 'group.inviteFlow';
  /// 候选为群成员
  static const groupKickFlow = 'group.kickFlow';
  static const groupLeaveFlow = 'group.leaveFlow';
  static const groupDestroyFlow = 'group.destroyFlow';
  static const groupTransferFlow = 'group.transferFlow';
  static const messageSendImageFlow = 'message.sendImageFlow';
  static const messageSendVideoFlow = 'message.sendVideoFlow';
  /// 拍照或录像后发送
  static const messageSendCaptureFlow = 'message.sendCaptureFlow';
  static const messageSendFileFlow = 'message.sendFileFlow';
  static const messageSendLocationFlow = 'message.sendLocationFlow';
  static const messageSendCardFlow = 'message.sendCardFlow';
  static const messageSendVoiceFlow = 'message.sendVoiceFlow';
  static const messageRecallFlow = 'message.recallFlow';
  /// 选择转发目标后逐条转发消息
  static const messageForwardFlow = 'message.forwardFlow';
  /// 选择转发目标后合并转发为一条聊天记录消息
  static const messageForwardCombineFlow = 'message.forwardCombineFlow';
  /// 选择举报分类与说明后提交举报
  static const messageReportFlow = 'message.reportFlow';
  /// 基于群消息创建话题并进入话题聊天页
  static const threadCreateFlow = 'thread.createFlow';
}

abstract final class ContactAddFlowSteps {
  static const compose = 'compose';
  static const send = 'send';
}

abstract final class ContactRemoveFlowSteps {
  static const confirm = 'confirm';
  static const remove = 'remove';
}

abstract final class ConversationDeleteFlowSteps {
  static const confirm = 'confirm';
  static const delete = 'delete';
}

abstract final class GroupCreateFlowSteps {
  static const selectMembers = 'selectMembers';
  static const fillInfo = 'fillInfo';
  static const create = 'create';
  static const openChat = 'openChat';
}

abstract final class GroupInviteFlowSteps {
  static const selectMembers = 'selectMembers';
  static const add = 'add';
}

abstract final class GroupKickFlowSteps {
  static const selectMembers = 'selectMembers';
  static const confirm = 'confirm';
  static const remove = 'remove';
}

abstract final class GroupLeaveFlowSteps {
  static const confirm = 'confirm';
  static const leave = 'leave';
  static const exitToList = 'exitToList';
}

abstract final class GroupDestroyFlowSteps {
  static const confirm = 'confirm';
  static const destroy = 'destroy';
  static const exitToList = 'exitToList';
}

abstract final class GroupTransferFlowSteps {
  static const selectMember = 'selectMember';
  static const confirm = 'confirm';
  static const transfer = 'transfer';
}

abstract final class MessageSendImageFlowSteps {
  static const pick = 'pick';
  static const send = 'send';
}

abstract final class MessageSendVideoFlowSteps {
  static const pick = 'pick';
  static const send = 'send';
}

abstract final class MessageSendCaptureFlowSteps {
  static const capture = 'capture';
  static const send = 'send';
}

abstract final class MessageSendFileFlowSteps {
  static const pick = 'pick';
  static const send = 'send';
}

abstract final class MessageSendLocationFlowSteps {
  static const pick = 'pick';
  static const send = 'send';
}

abstract final class MessageSendCardFlowSteps {
  static const pick = 'pick';
  static const confirm = 'confirm';
  static const send = 'send';
}

abstract final class MessageSendVoiceFlowSteps {
  static const record = 'record';
  static const send = 'send';
}

abstract final class MessageRecallFlowSteps {
  static const confirm = 'confirm';
  static const recall = 'recall';
}

abstract final class MessageForwardFlowSteps {
  static const selectTarget = 'selectTarget';
  static const forward = 'forward';
}

abstract final class MessageForwardCombineFlowSteps {
  static const selectTarget = 'selectTarget';
  static const forwardCombine = 'forwardCombine';
}

abstract final class MessageReportFlowSteps {
  static const fillReason = 'fillReason';
  static const report = 'report';
}

abstract final class ThreadCreateFlowSteps {
  static const create = 'create';
  static const openThread = 'openThread';
}

abstract final class ComposerPlusActions {
  /// 相册
  static const image = 'image';
  /// 拍摄
  static const camera = 'camera';
  /// 视频
  static const video = 'video';
  /// 文件
  static const file = 'file';
  /// 位置
  static const location = 'location';
  /// 名片
  static const card = 'card';
  /// 快捷回复
  static const quickReply = 'quickReply';
  /// 语音通话
  static const callAudio = 'callAudio';
  /// 视频通话
  static const callVideo = 'callVideo';
}

abstract final class MessageLongPressActions {
  /// 复制
  static const copy = 'copy';
  /// 引用
  static const reply = 'reply';
  /// 撤回
  static const recall = 'recall';
  /// 删除
  static const delete = 'delete';
  /// 转发
  static const forward = 'forward';
  /// 多选
  static const multiSelect = 'multiSelect';
  /// 表情回应
  static const reaction = 'reaction';
  /// 翻译
  static const translate = 'translate';
  /// 转文字
  static const voiceToText = 'voiceToText';
  /// 置顶
  static const pin = 'pin';
  /// 编辑
  static const edit = 'edit';
  /// 举报
  static const report = 'report';
  /// 话题
  static const thread = 'thread';
}

abstract final class ConversationLongPressActions {
  /// 置顶
  static const pin = 'pin';
  /// 免打扰
  static const mute = 'mute';
  /// 标为已读
  static const markRead = 'markRead';
  /// 清空聊天记录
  static const clearMessages = 'clearMessages';
  /// 删除
  static const delete = 'delete';
}

abstract final class ConversationSwipeActions {
  /// 置顶
  static const pin = 'pin';
  /// 免打扰
  static const mute = 'mute';
  /// 删除
  static const delete = 'delete';
}

abstract final class ChatHeaderActionsActions {
  /// 语音通话
  static const callAudio = 'callAudio';
  /// 视频通话
  static const callVideo = 'callVideo';
}

abstract final class UserProfileActionsActions {
  /// 发消息
  static const sendMessage = 'sendMessage';
  /// 加好友
  static const addContact = 'addContact';
  /// 删除好友
  static const removeContact = 'removeContact';
}

abstract final class GroupDetailActionsActions {
  /// 邀请成员
  static const invite = 'invite';
  /// 移除成员
  static const kick = 'kick';
  /// 转让群主
  static const transfer = 'transfer';
  /// 话题
  static const thread = 'thread';
  /// 退出群聊
  static const leave = 'leave';
  /// 解散群聊
  static const destroy = 'destroy';
}

abstract final class GroupMemberActionsActions {
  /// 发消息
  static const sendMessage = 'sendMessage';
  /// 查看资料
  static const viewProfile = 'viewProfile';
  /// 设为管理员
  static const setAdmin = 'setAdmin';
  /// 移出群聊
  static const remove = 'remove';
}

class FlowStepSpec {
  const FlowStepSpec(this.id, this.kind, this.target);
  final String id;
  final String kind;
  final String target;
}

abstract final class FlowStepSpecs {
  static const contactAddFlow = <FlowStepSpec>[
    FlowStepSpec('compose', 'page', 'requestCompose'),
    FlowStepSpec('send', 'op', 'contact.sendRequest'),
  ];
  static const contactRemoveFlow = <FlowStepSpec>[
    FlowStepSpec('confirm', 'op', 'dialog.confirm'),
    FlowStepSpec('remove', 'op', 'contact.remove'),
  ];
  static const conversationDeleteFlow = <FlowStepSpec>[
    FlowStepSpec('confirm', 'op', 'dialog.confirm'),
    FlowStepSpec('delete', 'op', 'conversation.delete'),
  ];
  static const groupCreateFlow = <FlowStepSpec>[
    FlowStepSpec('selectMembers', 'op', 'members.select'),
    FlowStepSpec('fillInfo', 'page', 'groupInfoForm'),
    FlowStepSpec('create', 'op', 'group.create'),
    FlowStepSpec('openChat', 'nav', 'chat'),
  ];
  static const groupInviteFlow = <FlowStepSpec>[
    FlowStepSpec('selectMembers', 'op', 'members.select'),
    FlowStepSpec('add', 'op', 'group.addMembers'),
  ];
  static const groupKickFlow = <FlowStepSpec>[
    FlowStepSpec('selectMembers', 'op', 'members.select'),
    FlowStepSpec('confirm', 'op', 'dialog.confirm'),
    FlowStepSpec('remove', 'op', 'group.removeMembers'),
  ];
  static const groupLeaveFlow = <FlowStepSpec>[
    FlowStepSpec('confirm', 'op', 'dialog.confirm'),
    FlowStepSpec('leave', 'op', 'group.leave'),
    FlowStepSpec('exitToList', 'nav', 'conversationList'),
  ];
  static const groupDestroyFlow = <FlowStepSpec>[
    FlowStepSpec('confirm', 'op', 'dialog.confirm'),
    FlowStepSpec('destroy', 'op', 'group.destroy'),
    FlowStepSpec('exitToList', 'nav', 'conversationList'),
  ];
  static const groupTransferFlow = <FlowStepSpec>[
    FlowStepSpec('selectMember', 'op', 'members.select'),
    FlowStepSpec('confirm', 'op', 'dialog.confirm'),
    FlowStepSpec('transfer', 'op', 'group.transferOwner'),
  ];
  static const messageSendImageFlow = <FlowStepSpec>[
    FlowStepSpec('pick', 'op', 'media.pickImage'),
    FlowStepSpec('send', 'op', 'message.send'),
  ];
  static const messageSendVideoFlow = <FlowStepSpec>[
    FlowStepSpec('pick', 'op', 'media.pickVideo'),
    FlowStepSpec('send', 'op', 'message.send'),
  ];
  static const messageSendCaptureFlow = <FlowStepSpec>[
    FlowStepSpec('capture', 'op', 'media.capture'),
    FlowStepSpec('send', 'op', 'message.send'),
  ];
  static const messageSendFileFlow = <FlowStepSpec>[
    FlowStepSpec('pick', 'op', 'file.pick'),
    FlowStepSpec('send', 'op', 'message.send'),
  ];
  static const messageSendLocationFlow = <FlowStepSpec>[
    FlowStepSpec('pick', 'op', 'location.pick'),
    FlowStepSpec('send', 'op', 'message.send'),
  ];
  static const messageSendCardFlow = <FlowStepSpec>[
    FlowStepSpec('pick', 'op', 'contact.pick'),
    FlowStepSpec('confirm', 'op', 'dialog.confirm'),
    FlowStepSpec('send', 'op', 'message.send'),
  ];
  static const messageSendVoiceFlow = <FlowStepSpec>[
    FlowStepSpec('record', 'op', 'voice.record'),
    FlowStepSpec('send', 'op', 'message.send'),
  ];
  static const messageRecallFlow = <FlowStepSpec>[
    FlowStepSpec('confirm', 'op', 'dialog.confirm'),
    FlowStepSpec('recall', 'op', 'message.recall'),
  ];
  static const messageForwardFlow = <FlowStepSpec>[
    FlowStepSpec('selectTarget', 'page', 'forwardTarget'),
    FlowStepSpec('forward', 'op', 'message.forward'),
  ];
  static const messageForwardCombineFlow = <FlowStepSpec>[
    FlowStepSpec('selectTarget', 'page', 'forwardTarget'),
    FlowStepSpec('forwardCombine', 'op', 'message.forwardCombine'),
  ];
  static const messageReportFlow = <FlowStepSpec>[
    FlowStepSpec('fillReason', 'page', 'reportMessage'),
    FlowStepSpec('report', 'op', 'message.report'),
  ];
  static const threadCreateFlow = <FlowStepSpec>[
    FlowStepSpec('create', 'op', 'thread.create'),
    FlowStepSpec('openThread', 'nav', 'threadChat'),
  ];
}
