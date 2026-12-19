import 'package:flutter/material.dart';

import '../kit.dart';
import '../contact_ops.dart';
import '../intent.dart';

/// 群详情页：有一个成员按钮，点击时 emit groupMember.tap。
/// 使用 Kit.instance 单例（也可通过构造函数接收以便测试）。
class GroupDetailPage extends StatelessWidget {
  final Kit kit;
  final String groupId;
  final String memberId;

  const GroupDetailPage({
    super.key,
    required this.kit,
    required this.groupId,
    this.memberId = 'user-1',
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('群详情')),
      body: Center(
        child: ElevatedButton(
          key: const Key('member_btn'),
          onPressed: () {
            kit.intents.emit(
              ContactIntents.groupMemberTap,
              GroupMemberPayload(groupId: groupId, userId: memberId),
            );
          },
          child: Text('成员: $memberId'),
        ),
      ),
    );
  }
}
