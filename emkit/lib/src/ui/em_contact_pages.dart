import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_kit.dart';
import '../generated/catalog.dart';
import 'em_chat_page.dart';
import 'em_group_pages.dart';
import 'em_theme.dart';

/// 通讯录页面（PageIds.contactList）。
/// 包含顶部搜索框、「新的朋友」（带红点）与「我的群聊」彩色图标入口、好友列表与添加好友入口。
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
  final TextEditingController _searchController = TextEditingController();
  String _keyword = '';

  @override
  void initState() {
    super.initState();
    unawaited(_kit.run<void, ContactLoadListOutput>(Ops.contactLoadList, null));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 构建彩色圆角图标入口块
  Widget _buildColoredIcon(IconData icon, Color color) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(11),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: Colors.white, size: 21),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Column(
        children: [
          // 顶部圆角搜索框
          Container(
            color: EmColors.surface,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: EmSearchBar(
              fieldKey: const Key('em_contact_search_field'),
              controller: _searchController,
              hintText: '搜索好友昵称或 ID',
              onChanged: (v) => setState(() => _keyword = v.trim().toLowerCase()),
            ),
          ),
          const Divider(height: 1, color: EmColors.line),
          Expanded(
            child: RefreshIndicator(
              color: EmColors.brand,
              onRefresh: () => _kit.run<void, ContactLoadListOutput>(
                Ops.contactLoadList,
                null,
              ),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  // 功能入口分组卡片：「新的朋友」+「我的群聊」
                  Container(
                    color: EmColors.surface,
                    child: Column(
                      children: [
                        StreamBuilder<List<ContactRequest>>(
                          stream: _kit.dataLayer.contactRequestStream,
                          initialData: _kit.dataLayer.contactRequests,
                          builder: (context, snapshot) {
                            final pending = _kit.dataLayer.pendingRequestCount;
                            return ListTile(
                              key: const Key('em_contact_requests_entry'),
                              leading: _buildColoredIcon(
                                Icons.person_add_alt_1,
                                EmColors.amber,
                              ),
                              title: const Text(
                                '新的朋友',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  color: EmColors.ink,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (pending > 0) ...[
                                    EmUnreadBadge(count: pending),
                                    const SizedBox(width: 6),
                                  ],
                                  const Icon(
                                    Icons.chevron_right,
                                    color: EmColors.muted,
                                  ),
                                ],
                              ),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const EmContactRequestListPage(),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                        const Divider(
                          height: 1,
                          indent: 72,
                          color: EmColors.line,
                        ),
                        ListTile(
                          key: const Key('em_contact_groups_entry'),
                          leading: _buildColoredIcon(
                            Icons.groups_rounded,
                            EmColors.brand,
                          ),
                          title: const Text(
                            '我的群聊',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: EmColors.ink,
                            ),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right,
                            color: EmColors.muted,
                          ),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const EmGroupListPage(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // 好友列表分组标题与内容
                  StreamBuilder<List<User>>(
                    stream: _kit.dataLayer.contactStream,
                    initialData: _kit.dataLayer.contacts,
                    builder: (context, snapshot) {
                      final allContacts = snapshot.data ?? const <User>[];
                      final contacts = _keyword.isEmpty
                          ? allContacts
                          : allContacts.where((u) {
                              final nick = (u.nickname ?? '').toLowerCase();
                              return nick.contains(_keyword) ||
                                  u.userId.toLowerCase().contains(_keyword);
                            }).toList();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                            child: Text(
                              '我的好友 (${contacts.length})',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: EmColors.muted,
                              ),
                            ),
                          ),
                          if (contacts.isEmpty)
                            Container(
                              width: double.infinity,
                              color: EmColors.surface,
                              padding: const EdgeInsets.symmetric(vertical: 40),
                              alignment: Alignment.center,
                              child: Text(
                                _keyword.isEmpty ? '暂无好友，点击右上角添加' : '未找到匹配的好友',
                                style: const TextStyle(
                                  color: EmColors.muted,
                                  fontSize: 14,
                                ),
                              ),
                            )
                          else
                            Container(
                              color: EmColors.surface,
                              child: Column(
                                children: List.generate(contacts.length, (i) {
                                  final user = contacts[i];
                                  final name = (user.nickname != null &&
                                          user.nickname!.isNotEmpty)
                                      ? user.nickname!
                                      : user.userId;
                                  return Column(
                                    children: [
                                      ListTile(
                                        key: Key('em_contact_${user.userId}'),
                                        leading: EmAvatar(
                                          name: name,
                                          seed: user.userId,
                                          avatarUrl: user.avatarUrl,
                                          size: 42,
                                          borderRadius: 11,
                                        ),
                                        title: Text(
                                          name,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w500,
                                            color: EmColors.ink,
                                          ),
                                        ),
                                        subtitle: name != user.userId
                                            ? Text(
                                                user.userId,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: EmColors.muted,
                                                ),
                                              )
                                            : null,
                                        onTap: () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) => EmUserProfilePage(
                                                userId: user.userId,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                      if (i < contacts.length - 1)
                                        const Divider(
                                          height: 1,
                                          indent: 72,
                                          color: EmColors.line,
                                        ),
                                    ],
                                  );
                                }),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (!widget.showAppBar) return body;

    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            key: const Key('em_contact_add_btn'),
            icon: const Icon(Icons.person_add_alt_1_outlined),
            tooltip: '添加好友',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EmAddContactPage(),
                ),
              );
            },
          ),
        ],
      ),
      body: body,
    );
  }
}

/// 添加好友页面：调用 `Ops.contactSearchUser`（宿主可 override 对接真模糊搜索）+ 附言发申请。
class EmAddContactPage extends StatefulWidget {
  const EmAddContactPage({super.key});

  @override
  State<EmAddContactPage> createState() => _EmAddContactPageState();
}

class _EmAddContactPageState extends State<EmAddContactPage> {
  final EmKit _kit = EmKit.instance;
  final TextEditingController _searchController = TextEditingController();
  List<User> _results = const [];
  bool _searching = false;
  bool _hasSearched = false;
  String? _error;
  final Set<String> _sentUserIds = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 执行用户搜索（通过 Ops.contactSearchUser 派发）
  Future<void> _doSearch() async {
    final kw = _searchController.text.trim();
    if (kw.isEmpty) {
      setState(() {
        _results = const [];
        _hasSearched = false;
        _error = null;
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _error = null;
      _hasSearched = true;
    });

    try {
      final out = await _kit.run(
        Ops.contactSearchUser,
        ContactSearchUserInput(keyword: kw),
      );
      if (mounted) {
        setState(() {
          _results = out.items;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _results = const [];
          _error = '搜索失败：$e';
        });
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  /// 弹出验证附言对话框并发送好友申请
  Future<void> _sendRequestWithReason(User user) async {
    var reason = '你好，我想添加你为好友';
    final displayName = (user.nickname != null && user.nickname!.isNotEmpty)
        ? user.nickname!
        : user.userId;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '添加 $displayName',
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: EmColors.ink,
          ),
        ),
        content: TextFormField(
          key: const Key('em_add_contact_reason'),
          initialValue: reason,
          onChanged: (v) => reason = v,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(
            labelText: '验证附言',
            hintText: '输入验证附言（可选）',
            filled: true,
            fillColor: EmColors.soft,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消', style: TextStyle(color: EmColors.muted)),
          ),
          TextButton(
            key: const Key('em_add_contact_send_confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              '发送申请',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    final trimmedReason = reason.trim();

    if (confirmed != true) return;

    try {
      await _kit.run(
        Ops.contactSendRequest,
        ContactSendRequestInput(
          userId: user.userId,
          reason: trimmedReason.isEmpty ? null : trimmedReason,
        ),
      );
      if (mounted) {
        setState(() => _sentUserIds.add(user.userId));
      }
      _kit.emitFeedback('info', '好友申请已发送');
    } catch (e) {
      _kit.emitFeedback('error', '发送申请失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: EmColors.background,
        appBar: AppBar(title: const Text('添加好友')),
        body: Column(
          children: [
            // 搜索输入栏
            Container(
              color: EmColors.surface,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: EmSearchBar(
                      fieldKey: const Key('em_add_contact_search_field'),
                      controller: _searchController,
                      hintText: '输入用户名或昵称搜索',
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _doSearch(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 38,
                    child: ElevatedButton(
                      key: const Key('em_add_contact_search_btn'),
                      onPressed: _searching ? null : _doSearch,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('搜索'),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: EmColors.line),
            Expanded(
              child: _buildBody(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_searching) {
      return const Center(
        child: CircularProgressIndicator(color: EmColors.brand),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            style: const TextStyle(color: EmColors.badge),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (!_hasSearched) {
      return const Center(
        child: Text(
          '输入对方用户名或昵称进行搜索',
          style: TextStyle(color: EmColors.muted, fontSize: 14),
        ),
      );
    }
    if (_results.isEmpty) {
      return const Center(
        child: Text(
          '未找到匹配的用户',
          style: TextStyle(color: EmColors.muted, fontSize: 14),
        ),
      );
    }

    return Container(
      color: EmColors.surface,
      child: ListView.separated(
        itemCount: _results.length,
        separatorBuilder: (_, __) => const Divider(
          height: 1,
          indent: 72,
          color: EmColors.line,
        ),
        itemBuilder: (context, index) {
          final user = _results[index];
          final name = (user.nickname != null && user.nickname!.isNotEmpty)
              ? user.nickname!
              : user.userId;
          final isSelf = user.userId == _kit.currentUserId;
          final isFriend = _kit.dataLayer.isContact(user.userId);
          final isSent = _sentUserIds.contains(user.userId);

          Widget trailing;
          if (isSelf) {
            trailing = const Text(
              '我自己',
              style: TextStyle(fontSize: 12, color: EmColors.muted),
            );
          } else if (isFriend) {
            trailing = const Text(
              '已是好友',
              style: TextStyle(fontSize: 12, color: EmColors.muted),
            );
          } else if (isSent) {
            trailing = const Text(
              '已申请',
              style: TextStyle(
                fontSize: 12,
                color: EmColors.brand,
                fontWeight: FontWeight.w500,
              ),
            );
          } else {
            trailing = SizedBox(
              height: 32,
              child: ElevatedButton(
                key: Key('em_search_add_${user.userId}'),
                onPressed: () => _sendRequestWithReason(user),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('添加', style: TextStyle(fontSize: 13)),
              ),
            );
          }

          return ListTile(
            key: Key('em_search_user_${user.userId}'),
            leading: EmAvatar(
              name: name,
              seed: user.userId,
              avatarUrl: user.avatarUrl,
              size: 44,
              borderRadius: 12,
            ),
            title: Text(
              name,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: EmColors.ink,
              ),
            ),
            subtitle: Text(
              'ID: ${user.userId}',
              style: const TextStyle(fontSize: 12, color: EmColors.muted),
            ),
            trailing: trailing,
            // 点击搜索结果行可直接进入用户资料页（发起单聊或管理好友）
            onTap: isSelf
                ? null
                : () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EmUserProfilePage(userId: user.userId),
                      ),
                    );
                  },
          );
        },
      ),
    );
  }
}

/// 好友申请列表页面（PageIds.contactRequestList）。
/// 每条直接展示完整附言与「同意 / 拒绝」按钮。
class EmContactRequestListPage extends StatelessWidget {
  const EmContactRequestListPage({super.key});

  @override
  Widget build(BuildContext context) {
    final kit = EmKit.instance;
    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(title: const Text('新的朋友')),
      body: StreamBuilder<List<ContactRequest>>(
        stream: kit.dataLayer.contactRequestStream,
        initialData: kit.dataLayer.contactRequests,
        builder: (context, snapshot) {
          final requests = snapshot.data ?? const [];
          if (requests.isEmpty) {
            return const Center(
              child: Text(
                '暂无好友申请',
                style: TextStyle(color: EmColors.muted, fontSize: 14),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: requests.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final req = requests[index];
              final name = (req.nickname != null && req.nickname!.isNotEmpty)
                  ? req.nickname!
                  : req.userId;
              final reasonText = (req.reason != null && req.reason!.trim().isNotEmpty)
                  ? req.reason!.trim()
                  : '请求添加你为好友';

              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: EmColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: EmColors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        EmAvatar(
                          name: name,
                          seed: req.userId,
                          avatarUrl: req.avatarUrl,
                          size: 44,
                          borderRadius: 12,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: EmColors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'ID: ${req.userId}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: EmColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (req.status != ContactRequestStatus.pending)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: req.status == ContactRequestStatus.accepted
                                  ? EmColors.brandSoft
                                  : EmColors.soft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              req.status == ContactRequestStatus.accepted
                                  ? '已同意'
                                  : '已拒绝',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color:
                                    req.status == ContactRequestStatus.accepted
                                        ? EmColors.brand
                                        : EmColors.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                    // 完整附言展示区域
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: EmColors.soft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        reasonText,
                        style: const TextStyle(
                          fontSize: 13,
                          color: EmColors.ink,
                          height: 1.4,
                        ),
                      ),
                    ),
                    if (req.status == ContactRequestStatus.pending) ...[
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton(
                            key: Key('em_req_decline_${req.userId}'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: EmColors.muted,
                              side: const BorderSide(color: EmColors.line),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 8,
                              ),
                            ),
                            onPressed: () => kit.run(
                              Ops.contactDeclineRequest,
                              ContactDeclineRequestInput(userId: req.userId),
                            ),
                            child: const Text('拒绝'),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton(
                            key: Key('em_req_accept_${req.userId}'),
                            style: ElevatedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 8,
                              ),
                            ),
                            onPressed: () => kit.run(
                              Ops.contactAcceptRequest,
                              ContactAcceptRequestInput(userId: req.userId),
                            ),
                            child: const Text('同意'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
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
    final displayName = (user.nickname != null && user.nickname!.isNotEmpty)
        ? user.nickname!
        : user.userId;
    final isFriend = kit.dataLayer.isContact(userId);

    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(title: const Text('用户资料')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: EmColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: EmColors.line),
            ),
            child: Column(
              children: [
                EmAvatar(
                  name: displayName,
                  seed: userId,
                  avatarUrl: user.avatarUrl,
                  size: 72,
                  borderRadius: 18,
                  fontSize: 28,
                ),
                const SizedBox(height: 14),
                Text(
                  displayName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: EmColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'ID: $userId',
                  style: const TextStyle(fontSize: 13, color: EmColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              key: const Key('em_profile_send_msg'),
              icon: const Icon(Icons.chat_bubble_outline, size: 19),
              label: const Text(
                '发消息',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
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
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('em_profile_add_contact'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: EmColors.brand,
                  backgroundColor: EmColors.surface,
                  side: const BorderSide(color: EmColors.brand),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.person_add_outlined, size: 19),
                label: const Text(
                  '加好友',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                onPressed: () async {
                  await kit.run(
                    Ops.contactSendRequest,
                    ContactSendRequestInput(userId: userId),
                  );
                  kit.emitFeedback('info', '好友申请已发送');
                },
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('em_profile_remove_contact'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: EmColors.badge,
                  backgroundColor: EmColors.surface,
                  side: const BorderSide(color: EmColors.line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.person_remove_outlined, size: 19),
                label: const Text(
                  '删除好友',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                onPressed: () async {
                  if (kit.navAdapter == null) {
                    final confirmed = await showEmConfirmDialog(
                      context,
                      title: '删除好友',
                      message: '确定要删除联系人「$displayName」吗？',
                      confirmText: '删除',
                      destructive: true,
                    );
                    if (!confirmed) return;
                    await kit.run(
                      Ops.contactRemove,
                      ContactRemoveInput(userId: userId),
                    );
                    if (context.mounted) Navigator.of(context).pop();
                    return;
                  }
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
    );
  }
}
