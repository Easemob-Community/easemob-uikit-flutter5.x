import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_kit.dart';
import '../nav_adapter.dart';
import 'em_contact_pages.dart';
import 'em_conversation_list_page.dart';

/// emkit 主入口宿主组件（EmKitHost）。
/// 提供开箱即用的双 Tab 界面（会话列表 + 通讯录），并在挂载时自动绑定全局导航适配层。
class EmKitHost extends StatefulWidget {
  /// 可选外部 NavigatorKey（若不传则自动创建内部 NavigatorKey）
  final GlobalKey<NavigatorState>? navigatorKey;

  /// 可选自定义顶部操作按钮（例如登出按钮）
  final List<Widget>? appBarActions;

  /// 初始选中的 Tab 索引（0=会话，1=通讯录）
  final int initialIndex;

  const EmKitHost({
    super.key,
    this.navigatorKey,
    this.appBarActions,
    this.initialIndex = 0,
  });

  @override
  State<EmKitHost> createState() => _EmKitHostState();
}

class _EmKitHostState extends State<EmKitHost> {
  late int _currentIndex;
  late final GlobalKey<NavigatorState> _navKey;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _navKey = widget.navigatorKey ?? GlobalKey<NavigatorState>();
    // 若外部尚未绑定 NavAdapter，自动绑定 FlutterNavAdapter
    if (EmKit.instance.navAdapter == null && widget.navigatorKey != null) {
      EmKit.instance.attachNavAdapter(FlutterNavAdapter(navigatorKey: _navKey));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = const [
      EmConversationListPage(showAppBar: true),
      EmContactListPage(showAppBar: true),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        key: const Key('em_kit_host_nav_bar'),
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: '会话',
          ),
          NavigationDestination(
            icon: Icon(Icons.contacts_outlined),
            selectedIcon: Icon(Icons.contacts),
            label: '通讯录',
          ),
        ],
      ),
    );
  }
}
