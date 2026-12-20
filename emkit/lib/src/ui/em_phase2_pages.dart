import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_data_layer.dart';
import '../core/em_kit.dart';
import '../generated/catalog.dart';
import 'em_theme.dart';

/// 合并转发消息气泡卡片（对应 MessageTypeIds.combine）。
/// 展示标题、最多 3 行摘要与底部「聊天记录」标识，点击触发 [Intents.messageCombineTap]。
class EmCombineBubble extends StatelessWidget {
  /// 合并转发消息对象
  final Message message;

  /// Kit 单例引用
  final EmKit kit;

  const EmCombineBubble({
    super.key,
    required this.message,
    required this.kit,
  });

  @override
  Widget build(BuildContext context) {
    final combine = message.combine;
    final title = (combine?.title.isNotEmpty ?? false)
        ? combine!.title
        : '聊天记录';
    final summary = combine?.summary ?? '';
    // 将摘要拆分为最多 3 行展示
    final summaryLines = summary
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .take(3)
        .toList();

    return InkWell(
      key: Key('em_combine_bubble_${message.messageId}'),
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        kit.intents.emit(
          Intents.messageCombineTap,
          MessageCombineTapPayload(messageId: message.messageId),
        );
      },
      child: Container(
        width: 230,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        decoration: BoxDecoration(
          color: EmColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: EmColors.line, width: 0.8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 卡片标题
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: EmColors.ink,
              ),
            ),
            if (summaryLines.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final line in summaryLines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: EmColors.muted,
                      height: 1.35,
                    ),
                  ),
                ),
            ],
            const Divider(height: 14, color: EmColors.line),
            const Row(
              children: [
                Icon(Icons.forum_outlined, size: 13, color: EmColors.muted),
                SizedBox(width: 4),
                Text(
                  '聊天记录',
                  style: TextStyle(fontSize: 11, color: EmColors.muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 会话置顶消息列表页（PageIds.pinnedMessages）。
/// 展示当前会话所有置顶消息，支持取消置顶与点击定位原消息。
class EmPinnedMessagesPage extends StatefulWidget {
  /// 会话 ID
  final String conversationId;

  /// 会话类型
  final ConversationType conversationType;

  const EmPinnedMessagesPage({
    super.key,
    required this.conversationId,
    required this.conversationType,
  });

  @override
  State<EmPinnedMessagesPage> createState() => _EmPinnedMessagesPageState();
}

class _EmPinnedMessagesPageState extends State<EmPinnedMessagesPage> {
  final EmKit _kit = EmKit.instance;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // 进入页面时从服务端拉取最新置顶列表
    unawaited(_loadPinned());
  }

  /// 拉取置顶消息列表
  Future<void> _loadPinned() async {
    try {
      await _kit.run(
        Ops.messageLoadPinned,
        MessageLoadPinnedInput(
          conversationId: widget.conversationId,
          type: widget.conversationType,
        ),
      );
    } catch (_) {
      // 网络失败时继续展示内存已有置顶缓存
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  /// 取消置顶单条消息
  Future<void> _unpin(String messageId) async {
    try {
      await _kit.run(
        Ops.messageUnpin,
        MessageUnpinInput(messageId: messageId),
      );
      _kit.emitFeedback('info', '已取消置顶');
    } catch (e) {
      _kit.emitFeedback('error', '取消置顶失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(title: const Text('置顶消息')),
      body: StreamBuilder<Map<String, List<PinnedMessageInfo>>>(
        stream: _kit.dataLayer.pinnedStream,
        initialData: {
          widget.conversationId:
              _kit.dataLayer.getPinnedMessages(widget.conversationId),
        },
        builder: (context, snapshot) {
          final items =
              snapshot.data?[widget.conversationId] ?? const <PinnedMessageInfo>[];
          if (_loading && items.isEmpty) {
            return const Center(
              child: CircularProgressIndicator(color: EmColors.brand),
            );
          }
          if (items.isEmpty) {
            return const Center(
              child: Text(
                '当前会话暂无置顶消息',
                style: TextStyle(color: EmColors.muted, fontSize: 14),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final info = items[index];
              final msg = _kit.dataLayer.findMessage(info.messageId);
              final senderId = msg?.from ?? info.operatorId;
              final senderName =
                  _kit.dataLayer.getUser(senderId)?.nickname ?? senderId;
              final preview = msg != null
                  ? formatMessagePreview(msg)
                  : '消息 ID：${info.messageId}';

              return Container(
                key: Key('em_pinned_item_${info.messageId}'),
                decoration: BoxDecoration(
                  color: EmColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: EmColors.line),
                ),
                child: ListTile(
                  leading: const Icon(
                    Icons.push_pin_outlined,
                    color: EmColors.brand,
                  ),
                  title: Text(
                    preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: EmColors.ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(
                    '由 ${senderName.isNotEmpty ? senderName : '成员'} 置顶',
                    style: const TextStyle(fontSize: 12, color: EmColors.muted),
                  ),
                  trailing: TextButton(
                    key: Key('em_unpin_btn_${info.messageId}'),
                    onPressed: () => _unpin(info.messageId),
                    child: const Text(
                      '取消置顶',
                      style: TextStyle(color: EmColors.badge, fontSize: 12),
                    ),
                  ),
                  onTap: () {
                    // 点击定位回跳原消息并高亮
                    _kit.dataLayer.highlightMessage(info.messageId);
                    Navigator.of(context).pop(info.messageId);
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// 选择转发目标会话页（PageIds.forwardTarget）。
/// 汇总已有会话、联系人与群组，支持多选目标并返回 [List<ForwardTarget>]。
class EmForwardTargetPage extends StatefulWidget {
  /// 页面标题
  final String title;

  const EmForwardTargetPage({
    super.key,
    this.title = '选择转发目标',
  });

  @override
  State<EmForwardTargetPage> createState() => _EmForwardTargetPageState();
}

class _EmForwardTargetPageState extends State<EmForwardTargetPage> {
  final EmKit _kit = EmKit.instance;
  final Map<String, ForwardTarget> _selected = <String, ForwardTarget>{};
  String _keyword = '';

  /// 汇总可转发目标（去重，按会话 -> 联系人 -> 群组顺序）
  List<_TargetCandidate> _buildCandidates() {
    final map = <String, _TargetCandidate>{};
    for (final c in _kit.dataLayer.conversations) {
      final key = '${c.type.value}:${c.conversationId}';
      map[key] = _TargetCandidate(
        key: key,
        target: ForwardTarget(conversationId: c.conversationId, type: c.type),
        title: (c.name != null && c.name!.isNotEmpty)
            ? c.name!
            : c.conversationId,
        subtitle: c.type == ConversationType.group ? '群聊' : '单聊',
      );
    }
    for (final u in _kit.dataLayer.contacts) {
      final key = '${ConversationType.single.value}:${u.userId}';
      map.putIfAbsent(
        key,
        () => _TargetCandidate(
          key: key,
          target: ForwardTarget(
            conversationId: u.userId,
            type: ConversationType.single,
          ),
          title: (u.nickname != null && u.nickname!.isNotEmpty)
              ? u.nickname!
              : u.userId,
          subtitle: '好友',
        ),
      );
    }
    for (final g in _kit.dataLayer.groups) {
      final key = '${ConversationType.group.value}:${g.groupId}';
      map.putIfAbsent(
        key,
        () => _TargetCandidate(
          key: key,
          target: ForwardTarget(
            conversationId: g.groupId,
            type: ConversationType.group,
          ),
          title: (g.name != null && g.name!.isNotEmpty) ? g.name! : g.groupId,
          subtitle: '群组',
        ),
      );
    }
    final list = map.values.toList();
    if (_keyword.isEmpty) return list;
    final lower = _keyword.toLowerCase();
    return list
        .where(
          (item) =>
              item.title.toLowerCase().contains(lower) ||
              item.target.conversationId.toLowerCase().contains(lower),
        )
        .toList();
  }

  /// 切换勾选某个转发目标
  void _toggle(_TargetCandidate item) {
    setState(() {
      if (_selected.containsKey(item.key)) {
        _selected.remove(item.key);
      } else {
        _selected[item.key] = item.target;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final candidates = _buildCandidates();
    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            key: const Key('em_forward_target_confirm_btn'),
            onPressed: _selected.isEmpty
                ? null
                : () => Navigator.of(context).pop(_selected.values.toList()),
            child: Text(
              _selected.isEmpty ? '发送' : '发送(${_selected.length})',
              style: TextStyle(
                color: _selected.isEmpty ? EmColors.muted : EmColors.brand,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // 顶部搜索栏
          Container(
            color: EmColors.surface,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: TextField(
              key: const Key('em_forward_target_search'),
              onChanged: (v) => setState(() => _keyword = v.trim()),
              decoration: InputDecoration(
                hintText: '搜索联系人或群聊',
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
                filled: true,
                fillColor: EmColors.soft,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const Divider(height: 1, color: EmColors.line),
          Expanded(
            child: candidates.isEmpty
                ? const Center(
                    child: Text(
                      '暂无可转发目标',
                      style: TextStyle(color: EmColors.muted, fontSize: 14),
                    ),
                  )
                : Container(
                    color: EmColors.surface,
                    child: ListView.separated(
                      itemCount: candidates.length,
                      separatorBuilder: (_, __) => const Divider(
                        height: 1,
                        indent: 64,
                        color: EmColors.line,
                      ),
                      itemBuilder: (context, index) {
                        final item = candidates[index];
                        final checked = _selected.containsKey(item.key);
                        return ListTile(
                          key: Key(
                            'em_forward_target_${item.target.conversationId}',
                          ),
                          leading: EmAvatar(
                            name: item.title,
                            seed: item.target.conversationId,
                            size: 40,
                            borderRadius: 10,
                          ),
                          title: Text(
                            item.title,
                            style: const TextStyle(
                              fontSize: 15,
                              color: EmColors.ink,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: Text(
                            item.subtitle,
                            style: const TextStyle(
                              fontSize: 12,
                              color: EmColors.muted,
                            ),
                          ),
                          trailing: Checkbox(
                            value: checked,
                            activeColor: EmColors.brand,
                            onChanged: (_) => _toggle(item),
                          ),
                          onTap: () => _toggle(item),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// 内部转发目标候选项
class _TargetCandidate {
  final String key;
  final ForwardTarget target;
  final String title;
  final String subtitle;

  const _TargetCandidate({
    required this.key,
    required this.target,
    required this.title,
    required this.subtitle,
  });
}

/// 合并转发聊天记录详情页（PageIds.combineDetail）。
/// 调用 [Ops.messageDownloadCombine] 拉取并按时间顺序展示合并转发中的子消息列表。
class EmCombineDetailPage extends StatefulWidget {
  /// 合并转发消息 ID
  final String messageId;

  /// 页面标题
  final String title;

  const EmCombineDetailPage({
    super.key,
    required this.messageId,
    this.title = '聊天记录',
  });

  @override
  State<EmCombineDetailPage> createState() => _EmCombineDetailPageState();
}

class _EmCombineDetailPageState extends State<EmCombineDetailPage> {
  final EmKit _kit = EmKit.instance;
  List<Message> _messages = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadDetail());
  }

  /// 调用 message.downloadCombine 拉取合并消息详情
  Future<void> _loadDetail() async {
    try {
      final out = await _kit.run(
        Ops.messageDownloadCombine,
        MessageDownloadCombineInput(messageId: widget.messageId),
      );
      if (mounted) {
        setState(() {
          _messages = out.messages;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '加载聊天记录失败：$e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(title: Text(widget.title)),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: EmColors.brand),
            )
          : _error != null
              ? Center(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: EmColors.badge),
                  ),
                )
              : _messages.isEmpty
                  ? const Center(
                      child: Text(
                        '暂无聊天记录明细',
                        style: TextStyle(color: EmColors.muted, fontSize: 14),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: _messages.length,
                      separatorBuilder: (_, __) => const Divider(
                        height: 18,
                        color: EmColors.line,
                      ),
                      itemBuilder: (context, index) {
                        final msg = _messages[index];
                        final sender =
                            _kit.dataLayer.getUser(msg.from)?.nickname ??
                                msg.from;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            EmAvatar(
                              name: sender,
                              seed: msg.from,
                              size: 34,
                              borderRadius: 8,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          sender,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: EmColors.muted,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        formatEmChatGroupTimestamp(
                                          msg.timestamp,
                                        ),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: EmColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formatMessagePreview(msg),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: EmColors.ink,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
    );
  }
}

/// 消息举报页面（PageIds.reportMessage）。
/// 选择举报原因分类并填写补充说明后提交 [Ops.messageReport]。
class EmReportMessagePage extends StatefulWidget {
  /// 被举报消息 ID
  final String messageId;

  const EmReportMessagePage({
    super.key,
    required this.messageId,
  });

  @override
  State<EmReportMessagePage> createState() => _EmReportMessagePageState();
}

class _EmReportMessagePageState extends State<EmReportMessagePage> {
  final EmKit _kit = EmKit.instance;
  final TextEditingController _reasonController = TextEditingController();

  // 标准举报分类选项
  static const List<String> _tags = <String>[
    '色情低俗',
    '广告骚扰',
    '欺诈诱导',
    '违法违规',
    '人身攻击',
    '其他',
  ];

  String _selectedTag = _tags.first;
  bool _submitting = false;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  /// 提交举报操作
  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      await _kit.run(
        Ops.messageReport,
        MessageReportInput(
          messageId: widget.messageId,
          tag: _selectedTag,
          reason: _reasonController.text.trim().isEmpty
              ? null
              : _reasonController.text.trim(),
        ),
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      _kit.emitFeedback('error', '提交举报失败：$e');
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(title: const Text('举报消息')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            '请选择举报原因',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: EmColors.muted,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: EmColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: EmColors.line),
            ),
            child: Column(
              children: _tags.map((tag) {
                final selected = _selectedTag == tag;
                return ListTile(
                  key: Key('em_report_tag_$tag'),
                  title: Text(
                    tag,
                    style: const TextStyle(fontSize: 15, color: EmColors.ink),
                  ),
                  trailing: Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: selected ? EmColors.brand : EmColors.muted,
                  ),
                  onTap: () => setState(() => _selectedTag = tag),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '补充说明（选填）',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: EmColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('em_report_reason_field'),
            controller: _reasonController,
            maxLines: 3,
            maxLength: 200,
            decoration: InputDecoration(
              hintText: '请简要说明违规内容...',
              filled: true,
              fillColor: EmColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: EmColors.line),
              ),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 46,
            child: ElevatedButton(
              key: const Key('em_report_submit_btn'),
              onPressed: _submitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: EmColors.brand,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                _submitting ? '提交中...' : '提交举报',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
