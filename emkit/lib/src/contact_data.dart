/// contact.add 流程共享数据（强类型，替代原来的 Map）。
class ContactAddData {
  final String groupId;
  final String userId;
  String? reason;
  dynamic extra;

  ContactAddData({
    required this.groupId,
    required this.userId,
    this.reason,
    this.extra,
  });
}
