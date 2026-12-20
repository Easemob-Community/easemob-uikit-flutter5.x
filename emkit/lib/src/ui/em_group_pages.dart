import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_kit.dart';
import '../generated/catalog.dart';
import 'em_chat_page.dart';
import 'em_contact_pages.dart';

/// 群列表页面（PageIds.groupList）。
class EmGroupListPage extends StatefulWidget {
  const EmGroupListPage({super.key});

  @override
  State<EmGroupListPage> createState() => _EmGroupListPageState();
}

class _EmGroupListPageState extends State<EmGroupListPage> {
  final EmKit _kit = EmKit.instance;

  @override
  void initState() {
    super.initState();
    unawaited(_kit.run(Ops.groupLoadJoined, const GroupLoadJoinedInput()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('我的群聊')),
      body: StreamBuilder<List<Group>>(
        stream: _kit.dataLayer.groupStream,
        initialData: _kit.dataLayer.groups,
        builder: (context, snapshot) {
          final groups = snapshot.data ?? const [];
          if (groups.isEmpty) {
            return const Center(
              child: Text('暂未加入任何群聊', style: TextStyle(color: Colors.grey)),
            );
          }
          return RefreshIndicator(
            onRefresh: () =>
                _kit.run(Ops.groupLoadJoined, const GroupLoadJoinedInput()),
            child: ListView.separated(
              itemCount: groups.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final g = groups[index];
                final title = (g.name != null && g.name!.isNotEmpty)
                    ? g.name!
                    : g.groupId;
                return ListTile(
                  key: Key('em_group_${g.groupId}'),
                  leading: const CircleAvatar(child: Icon(Icons.group)),
                  title: Text(title),
                  subtitle: Text('${g.memberCount} 人 · ID: ${g.groupId}'),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EmChatPage(
                          conversationId: g.groupId,
                          conversationType: ConversationType.group,
                          title: title,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// 群详情页面（PageIds.groupDetail）。
class EmGroupDetailPage extends StatefulWidget {
  final String groupId;

  const EmGroupDetailPage({super.key, required this.groupId});

  @override
  State<EmGroupDetailPage> createState() => _EmGroupDetailPageState();
}

class _EmGroupDetailPageState extends State<EmGroupDetailPage> {
  final EmKit _kit = EmKit.instance;
  Group? _group;

  @override
  void initState() {
    super.initState();
    _group = _kit.dataLayer.getGroup(widget.groupId);
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    try {
      final out = await _kit.run(
        Ops.groupFetchInfo,
        GroupFetchInfoInput(groupId: widget.groupId),
      );
      if (mounted) setState(() => _group = out.group);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final g = _group ?? Group(groupId: widget.groupId, memberCount: 0);
    final isOwner = g.ownerId != null && g.ownerId == _kit.currentUserId;

    return Scaffold(
      appBar: AppBar(title: const Text('群详情')),
      body: ListView(
        children: [
          ListTile(
            title: const Text('群名称'),
            subtitle: Text(g.name ?? g.groupId),
          ),
          ListTile(
            title: const Text('群 ID'),
            subtitle: Text(g.groupId),
          ),
          if (g.description != null && g.description!.isNotEmpty)
            ListTile(
              title: const Text('群简介'),
              subtitle: Text(g.description!),
            ),
          const Divider(),
          ListTile(
            key: const Key('em_group_members_tile'),
            leading: const Icon(Icons.people_outline),
            title: const Text('群成员'),
            subtitle: Text('${g.memberCount} 人'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EmGroupMemberListPage(groupId: widget.groupId),
                ),
              );
            },
          ),
          // 后续期入口：话题
          ListTile(
            leading: const Icon(Icons.forum_outlined),
            title: const Text('群话题'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _kit.emitFeatureUnavailable(FeatureIds.messageThread),
          ),
          const Divider(),
          if (isOwner)
            ListTile(
              key: const Key('em_group_destroy_btn'),
              leading: const Icon(Icons.delete_forever, color: Colors.red),
              title: const Text('解散群聊', style: TextStyle(color: Colors.red)),
              onTap: () async {
                final ok = await _kit.runFlow(
                  FlowNames.groupDestroyFlow,
                  GroupDestroyFlowData(groupId: widget.groupId),
                );
                if (ok && context.mounted) {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                }
              },
            )
          else
            ListTile(
              key: const Key('em_group_leave_btn'),
              leading: const Icon(Icons.exit_to_app, color: Colors.red),
              title: const Text('退出群聊', style: TextStyle(color: Colors.red)),
              onTap: () async {
                final ok = await _kit.runFlow(
                  FlowNames.groupLeaveFlow,
                  GroupLeaveFlowData(groupId: widget.groupId),
                );
                if (ok && context.mounted) {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                }
              },
            ),
        ],
      ),
    );
  }
}

/// 群成员列表页面（PageIds.groupMemberList）。
class EmGroupMemberListPage extends StatefulWidget {
  final String groupId;

  const EmGroupMemberListPage({super.key, required this.groupId});

  @override
  State<EmGroupMemberListPage> createState() => _EmGroupMemberListPageState();
}

class _EmGroupMemberListPageState extends State<EmGroupMemberListPage> {
  final EmKit _kit = EmKit.instance;
  List<GroupMember> _members = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _members = _kit.dataLayer.groupMembers(widget.groupId);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final out = await _kit.run(
        Ops.groupLoadMembers,
        GroupLoadMembersInput(groupId: widget.groupId),
      );
      if (mounted) {
        setState(() {
          _members = out.items;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _roleLabel(GroupMemberRole role) {
    switch (role) {
      case GroupMemberRole.owner:
        return '群主';
      case GroupMemberRole.admin:
        return '管理员';
      case GroupMemberRole.member:
        return '成员';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('群成员 (${_members.length})')),
      body: _loading && _members.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView.separated(
              itemCount: _members.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final member = _members[index];
                final user = _kit.dataLayer.getUser(member.userId);
                final name = user?.nickname ?? member.userId;
                return ListTile(
                  key: Key('em_group_member_${member.userId}'),
                  leading: CircleAvatar(
                    child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?'),
                  ),
                  title: Text(name),
                  trailing: Chip(
                    label: Text(
                      _roleLabel(member.role),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EmUserProfilePage(userId: member.userId),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
