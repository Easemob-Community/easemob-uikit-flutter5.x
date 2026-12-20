import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_kit.dart';
import '../generated/catalog.dart';
import '../nav_adapter.dart';
import 'em_contact_pages.dart';
import 'em_conversation_list_page.dart';
import 'em_theme.dart';

/// emkit 主入口宿主组件（EmKitHost）。
/// 提供开箱即用的三 Tab 界面（消息 + 通讯录 + 我的），并在挂载时自动绑定全局导航适配层。
class EmKitHost extends StatefulWidget {
  /// 可选外部 NavigatorKey（若不传则自动创建内部 NavigatorKey）
  final GlobalKey<NavigatorState>? navigatorKey;

  /// 可选自定义顶部操作按钮
  final List<Widget>? appBarActions;

  /// 初始选中的 Tab 索引（0=消息，1=通讯录，2=我的）
  final int initialIndex;

  /// 可选自定义「我的」页面（宿主如 demo 可传入对接 AppServer `/api/me` 的个人资料页）
  final Widget? profilePage;

  /// 可选退出登录回调（使用默认内置「我的」页时生效）
  final Future<void> Function()? onLogout;

  const EmKitHost({
    super.key,
    this.navigatorKey,
    this.appBarActions,
    this.initialIndex = 0,
    this.profilePage,
    this.onLogout,
  });

  @override
  State<EmKitHost> createState() => _EmKitHostState();
}

class _EmKitHostState extends State<EmKitHost> {
  final EmKit _kit = EmKit.instance;
  late int _currentIndex;
  late final GlobalKey<NavigatorState> _navKey;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 2);
    _navKey = widget.navigatorKey ?? GlobalKey<NavigatorState>();
    // 若外部尚未绑定 NavAdapter，自动绑定 FlutterNavAdapter
    if (_kit.navAdapter == null && widget.navigatorKey != null) {
      _kit.attachNavAdapter(FlutterNavAdapter(navigatorKey: _navKey));
    }
  }

  /// 构建带未读红点角标的底部导航图标
  Widget _buildBadgedIcon(IconData icon, int count) {
    if (count <= 0) return Icon(icon);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon),
        Positioned(
          right: -10,
          top: -6,
          child: EmUnreadBadge(count: count),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      const EmConversationListPage(showAppBar: true),
      const EmContactListPage(showAppBar: true),
      widget.profilePage ?? _DefaultEmProfilePage(onLogout: widget.onLogout),
    ];

    return Scaffold(
      backgroundColor: EmColors.background,
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: StreamBuilder<List<Conversation>>(
        stream: _kit.dataLayer.conversationStream,
        initialData: _kit.dataLayer.conversations,
        builder: (context, convSnap) {
          // 计算所有未免打扰会话的总未读数
          final totalUnread = (convSnap.data ?? const <Conversation>[]).fold<int>(
            0,
            (sum, c) => sum + (c.isMuted ? 0 : c.unreadCount),
          );
          return StreamBuilder<List<ContactRequest>>(
            stream: _kit.dataLayer.contactRequestStream,
            initialData: _kit.dataLayer.contactRequests,
            builder: (context, _) {
              final pendingReq = _kit.dataLayer.pendingRequestCount;
              return Container(
                decoration: const BoxDecoration(
                  color: EmColors.surface,
                  border: Border(top: BorderSide(color: EmColors.line, width: 0.8)),
                ),
                child: BottomNavigationBar(
                  key: const Key('em_kit_host_nav_bar'),
                  currentIndex: _currentIndex,
                  onTap: (idx) => setState(() => _currentIndex = idx),
                  backgroundColor: EmColors.surface,
                  elevation: 0,
                  type: BottomNavigationBarType.fixed,
                  selectedItemColor: EmColors.brand,
                  unselectedItemColor: EmColors.muted,
                  selectedFontSize: 12,
                  unselectedFontSize: 12,
                  items: [
                    BottomNavigationBarItem(
                      icon: _buildBadgedIcon(Icons.chat_bubble_outline, totalUnread),
                      activeIcon: _buildBadgedIcon(Icons.chat_bubble, totalUnread),
                      label: '消息',
                    ),
                    BottomNavigationBarItem(
                      icon: _buildBadgedIcon(Icons.people_outline, pendingReq),
                      activeIcon: _buildBadgedIcon(Icons.people, pendingReq),
                      label: '通讯录',
                    ),
                    const BottomNavigationBarItem(
                      icon: Icon(Icons.person_outline),
                      activeIcon: Icon(Icons.person),
                      label: '我的',
                    ),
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

/// 内置默认「我的」页面（当宿主未传入自定义 profilePage 时使用）。
class _DefaultEmProfilePage extends StatelessWidget {
  final Future<void> Function()? onLogout;

  const _DefaultEmProfilePage({this.onLogout});

  @override
  Widget build(BuildContext context) {
    final kit = EmKit.instance;
    final uid = kit.currentUserId ?? '未登录';
    final user = kit.currentUserId != null ? kit.dataLayer.getUser(uid) : null;
    final nickname = (user?.nickname != null && user!.nickname!.isNotEmpty)
        ? user.nickname!
        : uid;

    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: EmColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: EmColors.line),
            ),
            child: Row(
              children: [
                EmAvatar(
                  name: nickname,
                  seed: uid,
                  avatarUrl: user?.avatarUrl,
                  size: 58,
                  borderRadius: 16,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nickname,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: EmColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'ID: $uid',
                        style: const TextStyle(
                          fontSize: 13,
                          color: EmColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (onLogout != null) ...[
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                key: const Key('em_profile_logout_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: EmColors.badge,
                  side: const BorderSide(color: EmColors.line),
                  backgroundColor: EmColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () async {
                  final ok = await showEmConfirmDialog(
                    context,
                    title: '退出登录',
                    message: '确定要退出当前账号吗？',
                    confirmText: '退出登录',
                    destructive: true,
                  );
                  if (ok) {
                    await onLogout!();
                  }
                },
                child: const Text(
                  '退出登录',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
