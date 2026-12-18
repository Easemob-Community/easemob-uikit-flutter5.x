import 'package:flutter/material.dart';

import '../flow_context.dart';
import '../step_result.dart';

/// 用户详情步骤页：显示 userId，主按钮"加好友" → ok。
/// 系统返回 → back（通过 PopScope 拦截）。
class UserProfilePage extends StatelessWidget {
  final FlowContext ctx;

  const UserProfilePage({super.key, required this.ctx});

  @override
  Widget build(BuildContext context) {
    final userId = ctx.data['userId'] as String? ?? '';
    return PopScope<dynamic>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(StepResult.back);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text('用户: $userId')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('userId: $userId', key: const Key('user_id_text')),
              const SizedBox(height: 16),
              ElevatedButton(
                key: const Key('add_friend_btn'),
                onPressed: () {
                  Navigator.of(context).pop(StepResult.ok(null));
                },
                child: const Text('加好友'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
