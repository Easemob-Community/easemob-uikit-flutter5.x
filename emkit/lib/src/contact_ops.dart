import 'op.dart';
import 'intent.dart';

// ---- Input / Output types ----

class SendRequestInput {
  final String userId;
  final String? reason;
  const SendRequestInput({required this.userId, this.reason});
}

class SendRequestOutput {
  final String requestId;
  const SendRequestOutput({required this.requestId});
}

class GroupMemberPayload {
  final String groupId;
  final String userId;
  const GroupMemberPayload({required this.groupId, required this.userId});
}

// ---- Ops ----

class ContactOps {
  ContactOps._();
  static const sendRequest =
      Op<SendRequestInput, SendRequestOutput>('contact.sendRequest');
}

// ---- Intents ----

class ContactIntents {
  ContactIntents._();
  static const groupMemberTap =
      Intent<GroupMemberPayload>('groupMember.tap');
}
