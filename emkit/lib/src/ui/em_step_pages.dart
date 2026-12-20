import 'package:flutter/material.dart' hide ConnectionState;

import '../generated/catalog.dart';
import 'em_theme.dart';

/// 成员多选步骤页（PageIds.memberSelect）。
/// 与上下文无关：接收候选人列表与数量约束，确认后通过 Navigator.pop 返回 `List<String>`。
class EmMemberSelectPage extends StatefulWidget {
  final List<User> candidates;
  final List<String> preselected;
  final int minCount;
  final int maxCount;
  final String title;

  const EmMemberSelectPage({
    super.key,
    required this.candidates,
    this.preselected = const [],
    this.minCount = 1,
    this.maxCount = 50,
    this.title = '选择成员',
  });

  @override
  State<EmMemberSelectPage> createState() => _EmMemberSelectPageState();
}

class _EmMemberSelectPageState extends State<EmMemberSelectPage> {
  late final Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set<String>.from(widget.preselected);
  }

  void _toggle(String userId) {
    setState(() {
      if (_selected.contains(userId)) {
        _selected.remove(userId);
      } else if (_selected.length < widget.maxCount) {
        _selected.add(userId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _selected.length >= widget.minCount;
    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(
        title: Text('${widget.title} (${_selected.length})'),
        actions: [
          TextButton(
            key: const Key('em_member_select_confirm'),
            onPressed: canSubmit
                ? () => Navigator.of(context).pop<List<String>>(_selected.toList())
                : null,
            child: const Text('确定'),
          ),
        ],
      ),
      body: widget.candidates.isEmpty
          ? const Center(
              child: Text('暂无可选成员', style: TextStyle(color: EmColors.muted)),
            )
          : Container(
              color: EmColors.surface,
              child: ListView.builder(
                itemCount: widget.candidates.length,
                itemBuilder: (context, index) {
                  final user = widget.candidates[index];
                  final checked = _selected.contains(user.userId);
                  return CheckboxListTile(
                    value: checked,
                    activeColor: EmColors.brand,
                    onChanged: (_) => _toggle(user.userId),
                    title: Text(user.nickname ?? user.userId),
                    subtitle: user.nickname != null ? Text(user.userId) : null,
                  );
                },
              ),
            ),
    );
  }
}

/// 单选联系人步骤页（PageIds.contactPick，如发送名片时选择联系人）。
class EmContactPickPage extends StatelessWidget {
  final List<User> candidates;
  final String title;

  const EmContactPickPage({
    super.key,
    required this.candidates,
    this.title = '选择联系人',
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: candidates.isEmpty
          ? const Center(child: Text('暂无联系人'))
          : ListView.builder(
              itemCount: candidates.length,
              itemBuilder: (context, index) {
                final user = candidates[index];
                return ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      (user.nickname ?? user.userId).isNotEmpty
                          ? (user.nickname ?? user.userId)[0].toUpperCase()
                          : '?',
                    ),
                  ),
                  title: Text(user.nickname ?? user.userId),
                  subtitle: user.nickname != null ? Text(user.userId) : null,
                  onTap: () => Navigator.of(context).pop<String>(user.userId),
                );
              },
            ),
    );
  }
}

/// 示例位置选择页（PageIds.locationExample，由 builtin.location 提供，可被地图插件替换）。
class EmLocationExamplePage extends StatefulWidget {
  const EmLocationExamplePage({super.key});

  @override
  State<EmLocationExamplePage> createState() => _EmLocationExamplePageState();
}

class _EmLocationExamplePageState extends State<EmLocationExamplePage> {
  // 预设若干常用示例坐标（GCJ-02）
  static const List<Location> _presets = [
    Location(
      latitude: 39.908823,
      longitude: 116.397470,
      name: '环信示例位置（北京）',
      address: '北京市海淀区中关村软件园',
    ),
    Location(
      latitude: 31.230416,
      longitude: 121.473701,
      name: '人民广场（上海）',
      address: '上海市黄浦区人民大道',
    ),
    Location(
      latitude: 22.543099,
      longitude: 114.057868,
      name: '市民中心（深圳）',
      address: '深圳市福田区福中三路',
    ),
  ];

  int _selectedIdx = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('选择位置（示例）'),
        actions: [
          TextButton(
            key: const Key('em_location_send_btn'),
            onPressed: () =>
                Navigator.of(context).pop<Location>(_presets[_selectedIdx]),
            child: const Text('发送'),
          ),
        ],
      ),
      body: ListView.builder(
        itemCount: _presets.length,
        itemBuilder: (context, index) {
          final loc = _presets[index];
          final selected = index == _selectedIdx;
          return ListTile(
            leading: Icon(
              Icons.location_on,
              color: selected ? EmColors.brand : EmColors.muted,
            ),
            title: Text(loc.name ?? '位置'),
            subtitle: Text(loc.address ?? ''),
            trailing: selected ? const Icon(Icons.check, color: EmColors.brand) : null,
            onTap: () => setState(() => _selectedIdx = index),
          );
        },
      ),
    );
  }
}
