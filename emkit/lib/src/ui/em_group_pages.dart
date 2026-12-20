import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_kit.dart';
import '../generated/catalog.dart';
import 'em_chat_page.dart';
import 'em_contact_pages.dart';
import 'em_theme.dart';

/// 发起群聊页面（群名称输入 + 勾选好友多选列表）。
class EmCreateGroupPage extends StatefulWidget {
  const EmCreateGroupPage({super.key});

  @override
  State<EmCreateGroupPage> createState() => _EmCreateGroupPageState();
}

class _EmCreateGroupPageState extends State<EmCreateGroupPage> {
  final EmKit _kit = EmKit.instance;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedIds = <String>{};
  String _keyword = '';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    // 进入建群页时刷新好友列表作为多选候选
    unawaited(_kit.run<void, ContactLoadListOutput>(Ops.contactLoadList, null));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// 切换勾选某个好友
  void _toggleMember(String userId) {
    setState(() {
      if (_selectedIds.contains(userId)) {
        _selectedIds.remove(userId);
      } else {
        _selectedIds.add(userId);
      }
    });
  }

  /// 提交创建群聊并进入新群聊天页
  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _kit.emitFeedback('error', '请输入群名称');
      return;
    }
    setState(() => _submitting = true);
    try {
      final out = await _kit.run(
        Ops.groupCreate,
        GroupCreateInput(
          name: name,
          memberIds: _selectedIds.toList(),
          allowMemberInvite: true,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => EmChatPage(
            conversationId: out.groupId,
            conversationType: ConversationType.group,
            title: name,
          ),
        ),
      );
    } catch (e) {
      _kit.emitFeedback('error', '创建群聊失败：$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canCreate = !_submitting && _nameController.text.trim().isNotEmpty;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: EmColors.background,
        appBar: AppBar(
          title: const Text('发起群聊'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton(
                key: const Key('em_create_group_submit_btn'),
                onPressed: canCreate ? _submit : null,
                child: Text(
                  _selectedIds.isEmpty
                      ? '创建'
                      : '创建(${_selectedIds.length})',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: canCreate ? EmColors.brand : EmColors.muted,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            // 群名称输入卡片
            Container(
              color: EmColors.surface,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '群名称',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: EmColors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('em_create_group_name_field'),
                    controller: _nameController,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(fontSize: 15, color: EmColors.ink),
                    decoration: InputDecoration(
                      hintText: '输入群名称（必填）',
                      hintStyle: const TextStyle(color: EmColors.muted),
                      filled: true,
                      fillColor: EmColors.soft,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  EmSearchBar(
                    controller: _searchController,
                    hintText: '搜索好友',
                    onChanged: (val) => setState(() => _keyword = val.trim().toLowerCase()),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: EmColors.line),
            // 好友多选标题栏
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Text(
                '选择群成员（已选 ${_selectedIds.length} 人）',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: EmColors.muted,
                ),
              ),
            ),
            // 好友勾选列表
            Expanded(
              child: StreamBuilder<List<User>>(
                stream: _kit.dataLayer.contactStream,
                initialData: _kit.dataLayer.contacts,
                builder: (context, snapshot) {
                  final allContacts = snapshot.data ?? const <User>[];
                  final filtered = _keyword.isEmpty
                      ? allContacts
                      : allContacts.where((u) {
                          final name = (u.nickname ?? '').toLowerCase();
                          return name.contains(_keyword) ||
                              u.userId.toLowerCase().contains(_keyword);
                        }).toList();

                  if (filtered.isEmpty) {
                    return const Center(
                      child: Text(
                        '暂无可选好友',
                        style: TextStyle(color: EmColors.muted, fontSize: 14),
                      ),
                    );
                  }

                  return Container(
                    color: EmColors.surface,
                    child: ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(
                        height: 1,
                        indent: 72,
                        color: EmColors.line,
                      ),
                      itemBuilder: (context, index) {
                        final user = filtered[index];
                        final name = (user.nickname != null && user.nickname!.isNotEmpty)
                            ? user.nickname!
                            : user.userId;
                        final selected = _selectedIds.contains(user.userId);
                        return ListTile(
                          key: Key('em_create_group_member_${user.userId}'),
                          leading: EmAvatar(
                            name: name,
                            seed: user.userId,
                            avatarUrl: user.avatarUrl,
                            size: 40,
                            borderRadius: 10,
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
                          trailing: Checkbox(
                            value: selected,
                            activeColor: EmColors.brand,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(5),
                            ),
                            onChanged: (_) => _toggleMember(user.userId),
                          ),
                          onTap: () => _toggleMember(user.userId),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
      backgroundColor: EmColors.background,
      appBar: AppBar(
        title: const Text('我的群聊'),
        actions: [
          IconButton(
            key: const Key('em_group_list_create_btn'),
            icon: const Icon(Icons.add),
            tooltip: '发起群聊',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EmCreateGroupPage(),
                ),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<List<Group>>(
        stream: _kit.dataLayer.groupStream,
        initialData: _kit.dataLayer.groups,
        builder: (context, snapshot) {
          final groups = snapshot.data ?? const [];
          if (groups.isEmpty) {
            return const Center(
              child: Text(
                '暂未加入任何群聊',
                style: TextStyle(color: EmColors.muted),
              ),
            );
          }
          return RefreshIndicator(
            color: EmColors.brand,
            onRefresh: () =>
                _kit.run(Ops.groupLoadJoined, const GroupLoadJoinedInput()),
            child: Container(
              color: EmColors.surface,
              child: ListView.separated(
                itemCount: groups.length,
                separatorBuilder: (_, __) => const Divider(
                  height: 1,
                  indent: 72,
                  color: EmColors.line,
                ),
                itemBuilder: (context, index) {
                  final g = groups[index];
                  final title = (g.name != null && g.name!.isNotEmpty)
                      ? g.name!
                      : g.groupId;
                  return ListTile(
                    key: Key('em_group_${g.groupId}'),
                    leading: EmAvatar(
                      name: title,
                      seed: g.groupId,
                      isGroup: true,
                      size: 44,
                      borderRadius: 12,
                    ),
                    title: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: EmColors.ink,
                      ),
                    ),
                    subtitle: Text(
                      '${g.memberCount} 人 · ID: ${g.groupId}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: EmColors.muted,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: EmColors.muted,
                    ),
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

  /// 执行退群或解散群聊（确保无 NavAdapter 兜底时也弹出二次确认弹窗）
  Future<void> _handleDangerAction({required bool destroy}) async {
    if (_kit.navAdapter == null) {
      final confirmed = await showEmConfirmDialog(
        context,
        title: destroy ? '解散群聊' : '退出群聊',
        message: destroy
            ? '解散后所有成员将被移出，确定解散该群聊吗？'
            : '确定要退出该群聊吗？',
        confirmText: destroy ? '解散' : '退出',
        destructive: true,
      );
      if (!confirmed) return;
      if (destroy) {
        await _kit.run(Ops.groupDestroy, GroupDestroyInput(groupId: widget.groupId));
      } else {
        await _kit.run(Ops.groupLeave, GroupLeaveInput(groupId: widget.groupId));
      }
      if (mounted) {
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
      return;
    }

    final ok = destroy
        ? await _kit.runFlow(
            FlowNames.groupDestroyFlow,
            GroupDestroyFlowData(groupId: widget.groupId),
          )
        : await _kit.runFlow(
            FlowNames.groupLeaveFlow,
            GroupLeaveFlowData(groupId: widget.groupId),
          );
    if (ok && mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = _group ?? Group(groupId: widget.groupId, memberCount: 0);
    final isOwner = g.ownerId != null && g.ownerId == _kit.currentUserId;
    final groupTitle =
        (g.name != null && g.name!.isNotEmpty) ? g.name! : g.groupId;

    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(title: const Text('群详情')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 群基础信息卡片
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: EmColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: EmColors.line),
            ),
            child: Row(
              children: [
                EmAvatar(
                  name: groupTitle,
                  seed: g.groupId,
                  isGroup: true,
                  size: 52,
                  borderRadius: 14,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        groupTitle,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: EmColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '群 ID: ${g.groupId}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: EmColors.muted,
                        ),
                      ),
                      if (g.description != null && g.description!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          g.description!,
                          style: const TextStyle(
                            fontSize: 13,
                            color: EmColors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 群成员与群话题卡片
          Container(
            decoration: BoxDecoration(
              color: EmColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: EmColors.line),
            ),
            child: Column(
              children: [
                ListTile(
                  key: const Key('em_group_members_tile'),
                  leading: const Icon(Icons.people_outline, color: EmColors.brand),
                  title: const Text(
                    '群成员',
                    style: TextStyle(color: EmColors.ink, fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    '${g.memberCount} 人',
                    style: const TextStyle(color: EmColors.muted, fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: EmColors.muted),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            EmGroupMemberListPage(groupId: widget.groupId),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, indent: 56, color: EmColors.line),
                // 群话题入口（已安装 emkit_thread 插件时由意图路由打开话题列表，否则提示未开放）
                ListTile(
                  key: const Key('em_group_threads_tile'),
                  leading: const Icon(Icons.forum_outlined, color: EmColors.indigo),
                  title: const Text(
                    '群话题',
                    style: TextStyle(color: EmColors.ink, fontWeight: FontWeight.w500),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: EmColors.muted),
                  onTap: () {
                    if (_kit.intents.hasBinding(Intents.groupDetailThreadsTap)) {
                      _kit.intents.emit(
                        Intents.groupDetailThreadsTap,
                        GroupDetailThreadsTapPayload(groupId: widget.groupId),
                      );
                    } else {
                      _kit.emitFeatureUnavailable(FeatureIds.messageThread);
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // 危险操作：解散群聊 / 退出群聊（带二次确认）
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              key: Key(isOwner ? 'em_group_destroy_btn' : 'em_group_leave_btn'),
              style: OutlinedButton.styleFrom(
                foregroundColor: EmColors.badge,
                backgroundColor: EmColors.surface,
                side: const BorderSide(color: EmColors.line),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: Icon(isOwner ? Icons.delete_forever : Icons.exit_to_app),
              label: Text(
                isOwner ? '解散群聊' : '退出群聊',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              onPressed: () => _handleDangerAction(destroy: isOwner),
            ),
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
      backgroundColor: EmColors.background,
      appBar: AppBar(title: Text('群成员 (${_members.length})')),
      body: _loading && _members.isEmpty
          ? const Center(
              child: CircularProgressIndicator(color: EmColors.brand),
            )
          : Container(
              color: EmColors.surface,
              child: ListView.separated(
                itemCount: _members.length,
                separatorBuilder: (_, __) => const Divider(
                  height: 1,
                  indent: 72,
                  color: EmColors.line,
                ),
                itemBuilder: (context, index) {
                  final member = _members[index];
                  final user = _kit.dataLayer.getUser(member.userId);
                  final name = user?.nickname ?? member.userId;
                  final isOwnerOrAdmin = member.role != GroupMemberRole.member;
                  return ListTile(
                    key: Key('em_group_member_${member.userId}'),
                    leading: EmAvatar(
                      name: name,
                      seed: member.userId,
                      avatarUrl: user?.avatarUrl,
                      size: 40,
                      borderRadius: 10,
                    ),
                    title: Text(
                      name,
                      style: const TextStyle(
                        color: EmColors.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isOwnerOrAdmin
                            ? EmColors.brandSoft
                            : EmColors.soft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _roleLabel(member.role),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: isOwnerOrAdmin
                              ? EmColors.brand
                              : EmColors.muted,
                        ),
                      ),
                    ),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              EmUserProfilePage(userId: member.userId),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
    );
  }
}
