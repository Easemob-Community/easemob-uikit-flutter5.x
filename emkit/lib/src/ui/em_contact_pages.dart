import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_kit.dart';
import '../generated/catalog.dart';
import 'em_chat_page.dart';
import 'em_group_pages.dart';

/// 通讯录页面（PageIds.contactList）。
/// 包含好友申请入口（带未处理计数）、群聊入口、联系人列表与添加好友入口。
class EmContactListPage extends StatefulWidget {
  final String title;
  final bool showAppBar;

  const EmContactListPage({
    super.key,
    this.title = '通讯录',
    this.showAppBar = true,
  });

  @override
  State<EmContactListPage> createState() => _EmContactListPageState();
}

class _EmContactListPageState extends State<EmContactListPage> {
  final EmKit _kit = EmKit.instance;

  @override
  void initState() {
    super.initState();
    unawaited(_kit.run<void, ContactLoadListOutput>(Ops.contactLoadList, null));
  }

  /// 添加好友弹窗
  Future<void> _showAddContactDialog() async {
    final userIdCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加好友'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('em_add_contact_id'),
              controller: userIdCtrl,
              decoration: const InputDecoration(hintText: '对方用户 ID'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('em_add_contact_reason'),
              controller: reasonCtrl,
              decoration: const InputDecoration(hintText: '验证附言（可选）'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('发送申请'),
          ),
        ],
      ),
    );
    final uid = userIdCtrl.text.trim();
    final reason = reasonCtrl.text.trim();
    userIdCtrl.dispose();
    reasonCtrl.dispose();

    if (confirmed == true && uid.isNotEmpty) {
      await _kit.run(
        Ops.contactSendRequest,
        ContactSendRequestInput(
          userId: uid,
          reason: reason.isEmpty ? null : reason,
        ),
      );
      _kit.emitFeedback('info', 'contact.requestSent');
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = RefreshIndicator(
      onRefresh: () =>
          _kit.run<void, ContactLoadListOutput>(Ops.contactLoadList, null),
      child: ListView(
        children: [
          // 好友申请入口（实时展示未处理红点）
          StreamBuilder<List<ContactRequest>>(
            stream: _kit.dataLayer.contactRequestStream,
            initialData: _kit.dataLayer.contactRequests,
            builder: (context, snapshot) {
              final pending = _kit.dataLayer.pendingRequestCount;
              return ListTile(
                key: const Key('em_contact_requests_entry'),
                leading: const CircleAvatar(
                  backgroundColor: Colors.orange,
                  child: Icon(Icons.person_add, color: Colors.white),
                ),
                title: const Text('好友申请'),
                trailing: pending > 0
                    ? CircleAvatar(
                        radius: 11,
                        backgroundColor: Colors.red,
                        child: Text(
                          '$pending',
                          style: const TextStyle(color: Colors.white, fontSize: 11),
                        ),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const EmContactRequestListPage(),
                    ),
                  );
                },
              );
            },
          ),
          // 群聊列表入口
          ListTile(
            key: const Key('em_contact_groups_entry'),
            leading: const CircleAvatar(
              backgroundColor: Colors.indigo,
              child: Icon(Icons.group, color: Colors.white),
            ),
            title: const Text('群聊'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EmGroupListPage(),
                ),
              );
            },
          ),
          const Divider(height: 1),
          // 好友列表
          StreamBuilder<List<User>>(
            stream: _kit.dataLayer.contactStream,
            initialData: _kit.dataLayer.contacts,
            builder: (context, snapshot) {
              final contacts = snapshot.data ?? const [];
              if (contacts.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: Text('暂无联系人', style: TextStyle(color: Colors.grey)),
                  ),
                );
              }
              return Column(
                children: contacts.map((user) {
                  final name = user.nickname ?? user.userId;
                  return ListTile(
                    key: Key('em_contact_${user.userId}'),
                    leading: CircleAvatar(
                      child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?'),
                    ),
                    title: Text(name),
                    subtitle: user.nickname != null ? Text(user.userId) : null,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => EmUserProfilePage(userId: user.userId),
                        ),
                      );
                    },
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );

    if (!widget.showAppBar) return body;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            key: const Key('em_contact_add_btn'),
            icon: const Icon(Icons.person_add_alt_1),
            tooltip: '添加好友',
            onPressed: _showAddContactDialog,
          ),
        ],
      ),
      body: body,
    );
  }
}

/// 好友申请列表页面（PageIds.contactRequestList）。
class EmContactRequestListPage extends StatelessWidget {
  const EmContactRequestListPage({super.key});

  @override
  Widget build(BuildContext context) {
    final kit = EmKit.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('好友申请')),
      body: StreamBuilder<List<ContactRequest>>(
        stream: kit.dataLayer.contactRequestStream,
        initialData: kit.dataLayer.contactRequests,
        builder: (context, snapshot) {
          final requests = snapshot.data ?? const [];
          if (requests.isEmpty) {
            return const Center(
              child: Text('暂无好友申请', style: TextStyle(color: Colors.grey)),
            );
          }
          return ListView.separated(
            itemCount: requests.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final req = requests[index];
              final name = req.nickname ?? req.userId;
              Widget trailing;
              if (req.status == ContactRequestStatus.pending) {
                trailing = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      key: Key('em_req_decline_${req.userId}'),
                      onPressed: () => kit.run(
                        Ops.contactDeclineRequest,
                        ContactDeclineRequestInput(userId: req.userId),
                      ),
                      child: const Text('拒绝'),
                    ),
                    ElevatedButton(
                      key: Key('em_req_accept_${req.userId}'),
                      onPressed: () => kit.run(
                        Ops.contactAcceptRequest,
                        ContactAcceptRequestInput(userId: req.userId),
                      ),
                      child: const Text('同意'),
                    ),
                  ],
                );
              } else {
                trailing = Text(
                  req.status == ContactRequestStatus.accepted ? '已同意' : '已拒绝',
                  style: const TextStyle(color: Colors.grey),
                );
              }

              return ListTile(
                leading: CircleAvatar(
                  child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?'),
                ),
                title: Text(name),
                subtitle: Text(req.reason ?? '请求添加你为好友'),
                trailing: trailing,
              );
            },
          );
        },
      ),
    );
  }
}

/// 用户资料页面（PageIds.userProfile）。
class EmUserProfilePage extends StatelessWidget {
  final String userId;

  const EmUserProfilePage({super.key, required this.userId});

  @override
  Widget build(BuildContext context) {
    final kit = EmKit.instance;
    final user = kit.dataLayer.getUser(userId) ?? User(userId: userId);
    final displayName = user.nickname ?? user.userId;
    final isFriend = kit.dataLayer.isContact(userId);

    return Scaffold(
      appBar: AppBar(title: const Text('用户资料')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            CircleAvatar(
              radius: 36,
              child: Text(
                displayName.isNotEmpty ? displayName[0].toUpperCase() : '?',
                style: const TextStyle(fontSize: 28),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              displayName,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text('ID: $userId', style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: const Key('em_profile_send_msg'),
                icon: const Icon(Icons.chat),
                label: const Text('发消息'),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => EmChatPage(
                        conversationId: userId,
                        conversationType: ConversationType.single,
                        title: displayName,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            if (!isFriend)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('em_profile_add_contact'),
                  icon: const Icon(Icons.person_add),
                  label: const Text('加好友'),
                  onPressed: () async {
                    await kit.run(
                      Ops.contactSendRequest,
                      ContactSendRequestInput(userId: userId),
                    );
                    kit.emitFeedback('info', 'contact.requestSent');
                  },
                ),
              )
            else
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('em_profile_remove_contact'),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  icon: const Icon(Icons.person_remove),
                  label: const Text('删除好友'),
                  onPressed: () async {
                    final ok = await kit.runFlow(
                      FlowNames.contactRemoveFlow,
                      ContactRemoveFlowData(userId: userId),
                    );
                    if (ok && context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
