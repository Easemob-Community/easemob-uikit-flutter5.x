import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_kit.dart';
import '../generated/catalog.dart';
import '../utils/contact_index_helper.dart';
import 'em_chat_page.dart';
import 'em_group_pages.dart';
import 'em_theme.dart';

/// 通讯录页面（PageIds.contactList）。
/// 包含顶部搜索框、「新的朋友」（带红点）与「我的群聊」彩色图标入口、
/// 按中文拼音 A-Z/# 分组的好友列表、右侧可点击/连续滑动的字母索引栏以及中央大号字母提示气泡。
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
  /// 顶部功能入口单行固定高度（新的朋友 / 我的群聊）。
  static const double _kEntryTileHeight = 56.0;

  /// 顶部功能入口区总高度（两行入口 + 1px 分割线 + 10px 底部间距）。
  static const double _kEntriesSectionHeight = _kEntryTileHeight * 2 + 1.0 + 10.0;

  /// A-Z / # 分组头横条固定高度。
  static const double _kGroupHeaderHeight = 28.0;

  /// 单个好友列表项固定高度（确保索引定位偏移量像素级精确）。
  static const double _kContactItemHeight = 64.0;

  /// 组内好友分割线高度。
  static const double _kDividerHeight = 1.0;

  final EmKit _kit = EmKit.instance;
  final TextEditingController _searchController = TextEditingController();

  /// 通讯录主列表滚动控制器，供右侧字母索引栏快速跳转定位。
  final ScrollController _scrollController = ScrollController();

  /// 当前搜索关键词（小写去空格）。
  String _keyword = '';

  /// 当前索引栏高亮选中的字母（如 A-Z 或 #）。
  String? _activeLetter;

  /// 是否正在按住或拖动右侧字母索引栏（用于控制中央大号字母气泡显示）。
  bool _isDraggingIndex = false;

  /// 中央大号字母提示气泡当前展示的字母。
  String? _indicatorLetter;

  /// 最近一次渲染时各分组字母对应的列表起始滚动偏移量。
  Map<String, double> _groupOffsets = const <String, double>{};

  /// 最近一次渲染时的有序非空分组字母列表。
  List<String> _visibleLetters = const <String>[];

  @override
  void initState() {
    super.initState();
    // 监听列表滚动，实时同步右侧索引栏的当前高亮字母。
    _scrollController.addListener(_handleListScroll);
    unawaited(_kit.run<void, ContactLoadListOutput>(Ops.contactLoadList, null));
  }

  @override
  void dispose() {
    // 移除滚动监听并释放控制器资源。
    _scrollController.removeListener(_handleListScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// 监听主列表滚动位置，在非拖动索引栏状态下自动更新右侧高亮字母。
  void _handleListScroll() {
    if (_isDraggingIndex || _visibleLetters.isEmpty || !_scrollController.hasClients) {
      return;
    }
    // 预留微小容差，找到最后一个起始偏移量不超过当前滚动位置的分组字母。
    final currentOffset = _scrollController.offset + 2.0;
    String matched = _visibleLetters.first;
    for (final letter in _visibleLetters) {
      final offset = _groupOffsets[letter];
      if (offset != null && currentOffset >= offset) {
        matched = letter;
      } else {
        break;
      }
    }
    // 仅在命中字母变化时触发局部刷新。
    if (matched != _activeLetter && mounted) {
      setState(() => _activeLetter = matched);
    }
  }

  /// 计算当前分组列表中每个字母分组头在 ListView 内的精确滚动偏移量。
  Map<String, double> _computeGroupOffsets(List<ContactGroup> groups) {
    final offsets = <String, double>{};
    // 起始偏移量等于顶部功能入口区的固定总高度。
    double cursor = _kEntriesSectionHeight;
    for (final group in groups) {
      offsets[group.letter] = cursor;
      // 累加分组头高度与该分组所有好友项及组内分割线的总高度。
      final itemCount = group.contacts.length;
      final dividersHeight = itemCount > 1 ? (itemCount - 1) * _kDividerHeight : 0.0;
      cursor += _kGroupHeaderHeight + itemCount * _kContactItemHeight + dividersHeight;
    }
    return offsets;
  }

  /// 根据手指在右侧索引栏的纵向坐标计算命中的字母，并驱动列表滚动与气泡提示。
  void _handleIndexTouch(double localDy, double slotHeight) {
    // 按槽高换算命中下标，并安全夹紧在 0..26 范围内。
    final rawIndex = (localDy / slotHeight).floor();
    final index = rawIndex.clamp(0, kContactIndexLetters.length - 1);
    final letter = kContactIndexLetters[index];
    // 更新拖动状态、当前高亮字母与中央大号提示气泡字母。
    if (!_isDraggingIndex || _activeLetter != letter || _indicatorLetter != letter) {
      setState(() {
        _isDraggingIndex = true;
        _activeLetter = letter;
        _indicatorLetter = letter;
      });
    }
    // 若该字母存在对应分组且滚动控制器已挂载，则立即跳转到该分组顶部。
    final targetOffset = _groupOffsets[letter];
    if (targetOffset != null && _scrollController.hasClients) {
      final maxExtent = _scrollController.position.maxScrollExtent;
      final clampedOffset = targetOffset.clamp(0.0, maxExtent);
      _scrollController.jumpTo(clampedOffset);
    }
  }

  /// 松手或取消索引栏手势时自动隐藏中央大号字母提示气泡。
  void _handleIndexRelease() {
    if (_isDraggingIndex || _indicatorLetter != null) {
      setState(() {
        _isDraggingIndex = false;
        _indicatorLetter = null;
      });
    }
  }

  /// 构建彩色圆角图标入口块。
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

  /// 构建顶部固定高度的功能入口行（新的朋友 / 我的群聊）。
  Widget _buildEntryRow({
    required Key itemKey,
    required IconData icon,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
    int badgeCount = 0,
  }) {
    return SizedBox(
      height: _kEntryTileHeight,
      child: Material(
        color: EmColors.surface,
        child: InkWell(
          key: itemKey,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _buildColoredIcon(icon, iconColor),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: EmColors.ink,
                    ),
                  ),
                ),
                if (badgeCount > 0) ...[
                  EmUnreadBadge(count: badgeCount),
                  const SizedBox(width: 6),
                ],
                const Icon(
                  Icons.chevron_right,
                  color: EmColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 构建单个固定高度的好友列表项（右侧留白避免与字母索引栏重叠）。
  Widget _buildContactRow(BuildContext context, User user) {
    // 合并最新用户资料缓存，确保个人资料/好友头像更新后通讯录实时展示
    final latestUser = _kit.dataLayer.getUser(user.userId) ?? user;
    final name = resolveContactDisplayName(latestUser);
    return SizedBox(
      height: _kContactItemHeight,
      child: Material(
        color: EmColors.surface,
        child: InkWell(
          key: Key('em_contact_${latestUser.userId}'),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => EmUserProfilePage(userId: latestUser.userId),
              ),
            );
          },
          child: Padding(
            // 右侧预留 30px 空间，确保好友昵称/ID 不会被右侧字母索引栏遮挡。
            padding: const EdgeInsets.fromLTRB(16, 0, 30, 0),
            child: Row(
              children: [
                EmAvatar(
                  name: name,
                  seed: latestUser.userId,
                  avatarUrl: latestUser.avatarUrl,
                  size: 42,
                  borderRadius: 11,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: EmColors.ink,
                        ),
                      ),
                      if (name != latestUser.userId) ...[
                        const SizedBox(height: 2),
                        Text(
                          latestUser.userId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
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
        ),
      ),
    );
  }

  /// 构建右侧竖排 A-Z # 字母索引栏（支持点击与连续垂直滑动快速定位）。
  Widget _buildAlphabetIndexBar(Set<String> availableLetters, String? currentHighlight) {
    return Positioned(
      right: 2,
      top: 4,
      bottom: 4,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 根据可用高度动态计算单个字母槽高度，防止小屏或测试视口出现溢出。
          final slotHeight = (constraints.maxHeight / kContactIndexLetters.length).clamp(11.0, 18.0);
          // 圆形高亮徽章尺寸跟随槽高自适应。
          final badgeSize = (slotHeight - 1.0).clamp(11.0, 16.0);
          // 字母字号跟随槽高自适应。
          final fontSize = (slotHeight * 0.62).clamp(8.5, 11.0);
          return Center(
            child: GestureDetector(
              key: const Key('em_contact_index_bar'),
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => _handleIndexTouch(details.localPosition.dy, slotHeight),
              onTapUp: (_) => _handleIndexRelease(),
              onVerticalDragDown: (details) =>
                  _handleIndexTouch(details.localPosition.dy, slotHeight),
              onVerticalDragStart: (details) =>
                  _handleIndexTouch(details.localPosition.dy, slotHeight),
              onVerticalDragUpdate: (details) =>
                  _handleIndexTouch(details.localPosition.dy, slotHeight),
              onVerticalDragEnd: (_) => _handleIndexRelease(),
              onVerticalDragCancel: _handleIndexRelease,
              child: SizedBox(
                width: 24,
                height: slotHeight * kContactIndexLetters.length,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: kContactIndexLetters.map((letter) {
                    // 判断当前字母是否为高亮命中态及是否存在联系人数据。
                    final isActive = currentHighlight == letter;
                    final hasData = availableLetters.contains(letter);
                    return SizedBox(
                      key: Key('em_contact_index_item_$letter'),
                      width: 24,
                      height: slotHeight,
                      child: Center(
                        child: Container(
                          width: badgeSize,
                          height: badgeSize,
                          alignment: Alignment.center,
                          // 命中字母以翡翠绿 #0E8A78 圆底白字高亮显示。
                          decoration: isActive
                              ? const BoxDecoration(
                                  color: EmColors.brand,
                                  shape: BoxShape.circle,
                                )
                              : null,
                          child: Text(
                            letter,
                            style: TextStyle(
                              fontSize: fontSize,
                              height: 1.0,
                              fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                              color: isActive
                                  ? Colors.white
                                  : (hasData
                                      ? EmColors.ink.withValues(alpha: 0.72)
                                      : EmColors.muted.withValues(alpha: 0.55)),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(growable: false),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 构建屏幕中央半透明圆形大号字母提示气泡（按住/滑动索引条时显示，松手自动消失）。
  Widget _buildCenterIndexBubble() {
    final letter = _indicatorLetter;
    if (!_isDraggingIndex || letter == null) {
      return const SizedBox.shrink();
    }
    return Positioned.fill(
      child: IgnorePointer(
        child: Center(
          child: Container(
            key: const Key('em_contact_index_bubble'),
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: EmColors.ink.withValues(alpha: 0.72),
              shape: BoxShape.circle,
            ),
            child: Text(
              letter,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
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
            child: StreamBuilder<List<User>>(
              stream: _kit.dataLayer.contactStream,
              initialData: _kit.dataLayer.contacts,
              builder: (context, snapshot) {
                // 获取全量好友并按搜索关键词过滤。
                final allContacts = snapshot.data ?? const <User>[];
                final contacts = _keyword.isEmpty
                    ? allContacts
                    : allContacts.where((u) {
                        final nick = (u.nickname ?? '').toLowerCase();
                        return nick.contains(_keyword) ||
                            u.userId.toLowerCase().contains(_keyword);
                      }).toList();

                // 按中文拼音首字母与 A-Z/# 对过滤后的好友分组排序。
                final groups = groupContactsByLetter(contacts);
                _groupOffsets = _computeGroupOffsets(groups);
                _visibleLetters = groups.map((g) => g.letter).toList(growable: false);
                final availableLetters = _visibleLetters.toSet();
                // 确定当前高亮字母：拖动中优先显示命中字母，否则默认首分组字母。
                final currentHighlight = _isDraggingIndex
                    ? _activeLetter
                    : (_activeLetter != null && availableLetters.contains(_activeLetter)
                        ? _activeLetter
                        : (_visibleLetters.isNotEmpty ? _visibleLetters.first : null));

                return Stack(
                  children: [
                    RefreshIndicator(
                      color: EmColors.brand,
                      onRefresh: () => _kit.run<void, ContactLoadListOutput>(
                        Ops.contactLoadList,
                        null,
                      ),
                      child: ListView(
                        controller: _scrollController,
                        padding: const EdgeInsets.only(bottom: 24),
                        children: [
                          // 顶部功能入口分组卡片：「新的朋友」+「我的群聊」
                          Container(
                            color: EmColors.surface,
                            child: Column(
                              children: [
                                StreamBuilder<List<ContactRequest>>(
                                  stream: _kit.dataLayer.contactRequestStream,
                                  initialData: _kit.dataLayer.contactRequests,
                                  builder: (context, reqSnapshot) {
                                    final pending = _kit.dataLayer.pendingRequestCount;
                                    return _buildEntryRow(
                                      itemKey: const Key('em_contact_requests_entry'),
                                      icon: Icons.person_add_alt_1,
                                      iconColor: EmColors.amber,
                                      label: '新的朋友',
                                      badgeCount: pending,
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
                                const Divider(
                                  height: 1,
                                  indent: 72,
                                  color: EmColors.line,
                                ),
                                _buildEntryRow(
                                  itemKey: const Key('em_contact_groups_entry'),
                                  icon: Icons.groups_rounded,
                                  iconColor: EmColors.brand,
                                  label: '我的群聊',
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
                          // 无好友或无搜索结果时展示空状态卡片
                          if (groups.isEmpty)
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
                            // 按 A-Z / # 分组依次渲染浅灰分组头与纯白好友行列表
                            ...groups.map((group) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // 浅灰底色大写字母分组头横条
                                  Container(
                                    key: Key('em_contact_group_header_${group.letter}'),
                                    width: double.infinity,
                                    height: _kGroupHeaderHeight,
                                    color: EmColors.background,
                                    padding: const EdgeInsets.symmetric(horizontal: 16),
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      group.letter,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: EmColors.muted,
                                      ),
                                    ),
                                  ),
                                  // 该分组下的好友卡片区
                                  Container(
                                    color: EmColors.surface,
                                    child: Column(
                                      children: List.generate(group.contacts.length, (i) {
                                        final user = group.contacts[i];
                                        return Column(
                                          children: [
                                            _buildContactRow(context, user),
                                            if (i < group.contacts.length - 1)
                                              const Divider(
                                                height: _kDividerHeight,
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
                            }),
                        ],
                      ),
                    ),
                    // 列表非空时在右侧叠加竖排 A-Z # 字母索引栏
                    if (groups.isNotEmpty)
                      _buildAlphabetIndexBar(availableLetters, currentHighlight),
                    // 拖动/按住索引栏时在屏幕中央叠加半透明圆形大号字母提示气泡
                    _buildCenterIndexBubble(),
                  ],
                );
              },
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
