import 'package:flutter/material.dart';

/// 用户详情步骤页：显示 userId，主按钮"加好友" → pop(true)。
/// null pop = 系统返回 = back（由适配层识别，页面不处理）。
class UserProfilePage extends StatelessWidget {
  final String userId;

  const UserProfilePage({super.key, required this.userId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('用户: $userId')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('userId: $userId', key: const Key('user_id_text')),
            const SizedBox(height: 16),
            ElevatedButton(
              key: const Key('add_friend_btn'),
              // pop(true) 表示确认；null pop（系统返回）被适配层识别为 back
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('加好友'),
            ),
          ],
        ),
      ),
    );
  }
}
