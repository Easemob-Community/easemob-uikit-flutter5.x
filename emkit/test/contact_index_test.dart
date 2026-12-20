import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('contact_index_helper 中文拼音首字母与分组单元测试', () {
    test('典型中文姓名与常用姓氏拼音首字母 100% 准确', () {
      // 校验需求中列举的全部典型中文昵称首字母映射。
      expect(getContactInitialLetter('阿花'), 'A');
      expect(getContactInitialLetter('陈小明'), 'C');
      expect(getContactInitialLetter('杜杰'), 'D');
      expect(getContactInitialLetter('林知夏'), 'L');
      expect(getContactInitialLetter('苏婉清'), 'S');
      expect(getContactInitialLetter('王芳'), 'W');
      expect(getContactInitialLetter('张伟'), 'Z');
      expect(getContactInitialLetter('赵敏'), 'Z');

      // 校验常见多音姓氏与二级汉字姓氏/人名用字。
      expect(getContactInitialLetter('曾国藩'), 'Z');
      expect(getContactInitialLetter('单雄信'), 'S');
      expect(getContactInitialLetter('解连环'), 'X');
      expect(getContactInitialLetter('查良镛'), 'Z');
      expect(getContactInitialLetter('仇千仞'), 'Q');
      expect(getContactInitialLetter('翟志刚'), 'Z');
      expect(getContactInitialLetter('乐毅'), 'Y');
      expect(getContactInitialLetter('滕王'), 'T');
      expect(getContactInitialLetter('缪斯'), 'M');
      expect(getContactInitialLetter('晏殊'), 'Y');
      expect(getContactInitialLetter('琪琪'), 'Q');
    });

    test('英文取大写首字母，数字/符号/空白/Emoji 归入 #', () {
      // 英文大小写与前后空白处理。
      expect(getContactInitialLetter('alice'), 'A');
      expect(getContactInitialLetter('Bob'), 'B');
      expect(getContactInitialLetter('  zoe  '), 'Z');

      // 数字、符号、空串与 Emoji 统一归入 #。
      expect(getContactInitialLetter('123客服'), '#');
      expect(getContactInitialLetter('95588'), '#');
      expect(getContactInitialLetter('@官方助手'), '#');
      expect(getContactInitialLetter('_system'), '#');
      expect(getContactInitialLetter(''), '#');
      expect(getContactInitialLetter('   '), '#');
      expect(getContactInitialLetter('🔥热点'), '#');
    });

    test('优先按 nickname 排序分组，无昵称或空昵称回退 userId', () {
      // 构造包含中文昵称、英文昵称、无昵称（回退 userId）、数字/符号的混合好友列表。
      final contacts = <User>[
        const User(userId: 'u_zhao', nickname: '赵敏'),
        const User(userId: 'u_num', nickname: '10086'),
        const User(userId: 'bob_id'),
        const User(userId: 'u_ahua', nickname: '阿花'),
        const User(userId: 'u_chen', nickname: '陈小明'),
        const User(userId: 'u_du', nickname: '杜杰'),
        const User(userId: 'u_lin', nickname: '林知夏'),
        const User(userId: 'u_su', nickname: '苏婉清'),
        const User(userId: 'u_wang', nickname: '王芳'),
        const User(userId: 'u_zhang', nickname: '张伟'),
        const User(userId: 'u_blank', nickname: '   '),
        const User(userId: 'u_sym', nickname: '#公告'),
      ];

      // 执行分组并校验整体字母顺序（A -> Z -> #）。
      final groups = groupContactsByLetter(contacts);
      expect(
        groups.map((g) => g.letter).toList(),
        <String>['A', 'B', 'C', 'D', 'L', 'S', 'U', 'W', 'Z', '#'],
      );

      // 校验无昵称回退 userId 的用户进入 B（bob_id）与 U（u_blank）。
      final groupB = groups.firstWhere((g) => g.letter == 'B');
      expect(groupB.contacts.map((u) => u.userId).toList(), <String>['bob_id']);
      final groupU = groups.firstWhere((g) => g.letter == 'U');
      expect(groupU.contacts.map((u) => u.userId).toList(), <String>['u_blank']);

      // 校验同组 Z 内的「张伟」与「赵敏」均归入 Z 且稳定排序。
      final groupZ = groups.firstWhere((g) => g.letter == 'Z');
      expect(
        groupZ.contacts.map(resolveContactDisplayName).toList(),
        <String>['赵敏', '张伟'],
      );

      // 校验 # 组包含数字与符号联系人。
      final groupHash = groups.firstWhere((g) => g.letter == '#');
      expect(groupHash.contacts.length, 2);

      // 空输入返回空分组列表。
      expect(groupContactsByLetter(const <User>[]), isEmpty);
    });
  });

  group('EmContactListPage 分组渲染与右侧字母索引栏交互测试', () {
    setUp(() {
      EmKit.instance.reset();
    });

    testWidgets('展示入口区、A-Z/# 分组头、右侧索引栏并支持连续滑动跳转与中央气泡提示', (tester) async {
      // 准备覆盖多个字母与 # 的充足好友数据，确保列表可滚动。
      final kit = EmKit.instance;
      kit.setup(null);
      kit.dataLayer.setContacts(const <User>[
        User(userId: 'u1', nickname: '阿花'),
        User(userId: 'u2', nickname: '陈小明'),
        User(userId: 'u3', nickname: '杜杰'),
        User(userId: 'u4', nickname: '林知夏'),
        User(userId: 'u5', nickname: '苏婉清'),
        User(userId: 'u6', nickname: '王芳'),
        User(userId: 'u7', nickname: '王小明'),
        User(userId: 'u8', nickname: '王大锤'),
        User(userId: 'u9', nickname: '张伟'),
        User(userId: 'u10', nickname: '赵敏'),
        User(userId: 'u11', nickname: '10086客服'),
      ]);

      // 渲染通讯录页面。
      await tester.pumpWidget(
        MaterialApp(
          theme: EmTheme.lightTheme(),
          home: const EmContactListPage(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. 验证顶部搜索栏、「新的朋友」与「我的群聊」入口均保留。
      expect(find.byKey(const Key('em_contact_search_field')), findsOneWidget);
      expect(find.byKey(const Key('em_contact_requests_entry')), findsOneWidget);
      expect(find.byKey(const Key('em_contact_groups_entry')), findsOneWidget);

      // 2. 验证 A 分组头与右侧字母索引栏存在，且默认未显示中央大号气泡。
      expect(find.byKey(const Key('em_contact_group_header_A')), findsOneWidget);
      expect(find.byKey(const Key('em_contact_index_bar')), findsOneWidget);
      expect(find.byKey(const Key('em_contact_index_bubble')), findsNothing);

      // 3. 在右侧索引栏按下并连续滑动到字母 Z，验证中央大号字母气泡显示与翡翠绿高亮。
      final zItemFinder = find.byKey(const Key('em_contact_index_item_Z'));
      final aItemFinder = find.byKey(const Key('em_contact_index_item_A'));
      expect(zItemFinder, findsOneWidget);

      final gesture = await tester.startGesture(tester.getCenter(aItemFinder));
      await tester.pump();
      expect(find.byKey(const Key('em_contact_index_bubble')), findsOneWidget);

      // 连续垂直拖动到字母 Z，验证中央气泡更新为 Z 且列表滚动到 Z 分组。
      await gesture.moveTo(tester.getCenter(zItemFinder));
      await tester.pump();

      final bubbleFinder = find.byKey(const Key('em_contact_index_bubble'));
      expect(bubbleFinder, findsOneWidget);
      expect(
        find.descendant(of: bubbleFinder, matching: find.text('Z')),
        findsOneWidget,
      );

      // 验证命中字母 Z 的圆底高亮颜色为翡翠绿 #0E8A78。
      final zContainer = tester.widget<Container>(
        find.descendant(of: zItemFinder, matching: find.byType(Container)).first,
      );
      final decoration = zContainer.decoration as BoxDecoration?;
      expect(decoration?.color, const Color(0xFF0E8A78));
      expect(decoration?.shape, BoxShape.circle);

      // 验证列表已滚动并展示 Z 分组头与张伟/赵敏。
      expect(find.byKey(const Key('em_contact_group_header_Z')), findsOneWidget);

      // 4. 松手后中央大号字母气泡自动消失。
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('em_contact_index_bubble')), findsNothing);
    });
  });
}
