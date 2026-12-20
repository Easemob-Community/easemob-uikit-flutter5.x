import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';

/// 测试用自定义地图插件：替换内置 location 插件的 location.pick
class _CustomMapPlugin extends EmKitPlugin {
  @override
  String get id => 'plugin.amap';

  @override
  void install(EmPluginApi api) {
    api.registerOp(Ops.locationPick, (void _) async {
      return const LocationPickOutput(
        location: Location(
          latitude: 30.2741,
          longitude: 120.1551,
          name: '高德自定义位置',
          address: '杭州市西湖区',
        ),
      );
    });
  }
}

/// 冲突测试用插件 A
class _PluginA extends EmKitPlugin {
  @override
  String get id => 'plugin.a';

  @override
  void install(EmPluginApi api) {
    api.registerOp(Ops.locationPick, (void _) async {
      return const LocationPickOutput(
        location: Location(latitude: 1, longitude: 1, name: 'A'),
      );
    });
  }
}

/// 冲突测试用插件 B（未声明 replaces）
class _PluginBConflict extends EmKitPlugin {
  @override
  String get id => 'plugin.b';

  @override
  void install(EmPluginApi api) {
    api.registerOp(Ops.locationPick, (void _) async {
      return const LocationPickOutput(
        location: Location(latitude: 2, longitude: 2, name: 'B'),
      );
    });
  }
}

/// 冲突解决测试用插件 B（显式声明 replaces: ['plugin.a']）
class _PluginBReplaces extends EmKitPlugin {
  @override
  String get id => 'plugin.b.replace';

  @override
  List<String> get replaces => const ['plugin.a'];

  @override
  void install(EmPluginApi api) {
    api.registerOp(Ops.locationPick, (void _) async {
      return const LocationPickOutput(
        location: Location(latitude: 2, longitude: 2, name: 'B-replaced'),
      );
    });
  }
}

/// 依赖缺失测试用插件
class _PluginMissingDep extends EmKitPlugin {
  @override
  String get id => 'plugin.missing_dep';

  @override
  List<String> get requires => const ['plugin.not_installed'];

  @override
  void install(EmPluginApi api) {}
}

/// 所需 Op 缺失测试用插件
class _PluginMissingOp extends EmKitPlugin {
  @override
  String get id => 'plugin.missing_op';

  @override
  void install(EmPluginApi api) {
    api.declareRequiredOp('nonexistent.op');
  }
}

Message _makeTextMsg(
  String id,
  String convId,
  String text, {
  int timestamp = 1000,
  MessageDirection direction = MessageDirection.send,
  MessageStatus status = MessageStatus.sent,
}) {
  return Message(
    messageId: id,
    localId: id,
    conversationId: convId,
    conversationType: ConversationType.single,
    from: direction == MessageDirection.send ? 'me' : convId,
    to: direction == MessageDirection.send ? convId : 'me',
    type: MessageType.text,
    text: text,
    timestamp: timestamp,
    localTimestamp: timestamp,
    status: status,
    direction: direction,
    ext: const {},
  );
}

void main() {
  setUp(() {
    EmKit.instance.reset();
  });

  group('EmKit 核心 Op、中间件与数据层测试', () {
    test('beforeSend 中间件可修改消息 ext 并生效，op 事件正常派发', () async {
      final kit = EmKit.instance;
      kit.setup(null);

      final events = <String>[];
      kit.events.onAny((e) => events.add(e.name));

      kit.addBeforeSendMiddleware((msg) async {
        return Message(
          messageId: msg.messageId,
          localId: msg.localId,
          conversationId: msg.conversationId,
          conversationType: msg.conversationType,
          from: msg.from,
          to: msg.to,
          type: msg.type,
          text: msg.text,
          timestamp: msg.timestamp,
          localTimestamp: msg.localTimestamp,
          status: msg.status,
          direction: msg.direction,
          ext: {...msg.ext, 'fromMiddleware': 'yes'},
        );
      });

      final out = await kit.run(
        Ops.messageSend,
        MessageSendInput(message: _makeTextMsg('m1', 'u1', 'hello')),
      );

      expect(out.message.ext['fromMiddleware'], 'yes');
      expect(events, containsAll([EventNames.opStarted, EventNames.opFinished]));
    });

    test('洋葱式拦截器按后注册在外层顺序执行', () async {
      final kit = EmKit.instance;
      kit.setup(null);

      final order = <String>[];
      kit.intercept(Ops.contactSearchUser, (input, next) async {
        order.add('inner-before');
        final res = await next(input);
        order.add('inner-after');
        return res;
      });
      kit.intercept(Ops.contactSearchUser, (input, next) async {
        order.add('outer-before');
        final res = await next(input);
        order.add('outer-after');
        return res;
      });

      final out = await kit.run(
        Ops.contactSearchUser,
        const ContactSearchUserInput(keyword: 'alice'),
      );

      expect(out.items.first.userId, 'alice');
      expect(
        order,
        ['outer-before', 'inner-before', 'inner-after', 'outer-after'],
      );
    });

    test('数据层会话排序：置顶优先，同组按最后消息时间降序', () {
      final dl = EmKit.instance.dataLayer;
      dl.setConversations([
        const Conversation(
          conversationId: 'c1',
          type: ConversationType.single,
          unreadCount: 0,
          lastMessageAt: 100,
          isPinned: false,
          isMuted: false,
        ),
        const Conversation(
          conversationId: 'c2',
          type: ConversationType.single,
          unreadCount: 2,
          lastMessageAt: 300,
          isPinned: false,
          isMuted: false,
        ),
        const Conversation(
          conversationId: 'c3',
          type: ConversationType.single,
          unreadCount: 0,
          lastMessageAt: 50,
          isPinned: true,
          isMuted: false,
        ),
      ]);

      expect(dl.conversations.map((e) => e.conversationId).toList(), [
        'c3',
        'c2',
        'c1',
      ]);
    });

    test('localId 替换为 serverId 幂等，不产生重复消息', () {
      final dl = EmKit.instance.dataLayer;
      dl.activateMessageWindow('u1', ConversationType.single);

      final localMsg = _makeTextMsg(
        'local-1',
        'u1',
        'hi',
        status: MessageStatus.sending,
      );
      dl.upsertMessage(localMsg);
      expect(dl.messages, hasLength(1));

      final serverMsg = _makeTextMsg(
        'server-999',
        'u1',
        'hi',
        status: MessageStatus.sent,
      );
      dl.replaceLocalMessageWithServer('local-1', serverMsg);

      // 再次尝试写入旧 localId 必须被幂等忽略
      dl.upsertMessage(localMsg);
      expect(dl.messages, hasLength(1));
      expect(dl.messages.first.messageId, 'server-999');
    });

    test('logout 清空数据层，但不清空宿主注册的事件监听', () async {
      final kit = EmKit.instance;
      kit.setup(null);

      int eventCount = 0;
      kit.events.on(EventNames.feedback, (_) => eventCount++);

      kit.dataLayer.upsertContact(const User(userId: 'bob'));
      expect(kit.dataLayer.contacts, hasLength(1));

      await kit.logout();
      expect(kit.dataLayer.contacts, isEmpty);

      // 登出后宿主监听仍应存活
      kit.emitFeedback('info', 'still.alive');
      expect(eventCount, 1);
    });
  });

  group('EmKit 插件机制与冲突检测', () {
    test('默认加载全部一期内置插件，第三方插件可无冲突替换内置插件', () async {
      final kit = EmKit.instance;
      kit.setup(null, EmKitConfig(plugins: [_CustomMapPlugin()]));

      final out = await kit.run<void, LocationPickOutput>(Ops.locationPick, null);
      expect(out.location.name, '高德自定义位置');
    });

    test('两个第三方插件注册同一 Op 未声明 replaces 时 setup 报错', () {
      final kit = EmKit.instance;
      expect(
        () => kit.setup(
          null,
          EmKitConfig(plugins: [_PluginA(), _PluginBConflict()]),
        ),
        throwsA(isA<EmPluginError>()),
      );
    });

    test('第三方插件通过 replaces 显式声明替换时可正常生效', () async {
      final kit = EmKit.instance;
      kit.setup(
        null,
        EmKitConfig(plugins: [_PluginA(), _PluginBReplaces()]),
      );
      final out = await kit.run<void, LocationPickOutput>(Ops.locationPick, null);
      expect(out.location.name, 'B-replaced');
    });

    test('插件依赖缺失或声明的 Op 缺失时 setup 阶段直接报错', () {
      final kit = EmKit.instance;
      expect(
        () => kit.setup(null, EmKitConfig(plugins: [_PluginMissingDep()])),
        throwsA(isA<EmPluginError>()),
      );
      expect(
        () => kit.setup(null, EmKitConfig(plugins: [_PluginMissingOp()])),
        throwsA(isA<EmPluginError>()),
      );
    });
  });

  group('EmKit 核心 Flutter Widget 页面测试', () {
    testWidgets('EmKitHost 双 Tab 切换、会话进入聊天页、发送消息与加号网格后续期事件',
        (tester) async {
      final navKey = GlobalKey<NavigatorState>();
      final kit = EmKit.instance;
      kit.setup(null, EmKitConfig(navAdapter: FlutterNavAdapter(navigatorKey: navKey)));

      final unavailableFeatures = <String>[];
      kit.events.on(EventNames.featureUnavailable, (e) {
        final p = e.payload as FeatureUnavailablePayload;
        unavailableFeatures.add(p.feature);
      });

      kit.dataLayer.setConversations([
        Conversation(
          conversationId: 'alice',
          type: ConversationType.single,
          unreadCount: 3,
          lastMessage: _makeTextMsg('m0', 'alice', '早安', direction: MessageDirection.receive),
          lastMessageAt: 2000,
          isPinned: true,
          isMuted: false,
          name: '爱丽丝',
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          home: EmKitHost(navigatorKey: navKey),
        ),
      );
      await tester.pumpAndSettle();

      // 验证三 Tab 导航展示与会话列表展示
      expect(find.text('爱丽丝'), findsOneWidget);
      expect(find.text('3'), findsAtLeastNWidgets(1));
      expect(find.text('我的'), findsOneWidget);

      // 切换到通讯录 Tab，验证「新的朋友」与「我的群聊」入口，再切回「消息」Tab
      await tester.tap(find.text('通讯录'));
      await tester.pumpAndSettle();
      expect(find.text('新的朋友'), findsOneWidget);
      expect(find.text('我的群聊'), findsOneWidget);

      await tester.tap(find.text('消息').last);
      await tester.pumpAndSettle();

      // 点击会话进入聊天页
      await tester.tap(find.byKey(const Key('em_conv_alice')));
      await tester.pumpAndSettle();
      expect(find.byType(EmChatPage), findsOneWidget);

      // 发送一条文本消息（输入后自动切换为发送按钮，发送清空后切回 + 按钮）
      await tester.enterText(find.byKey(const Key('em_chat_input')), '你好 Flutter');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('em_chat_send_btn')));
      await tester.pumpAndSettle();
      expect(find.text('你好 Flutter'), findsOneWidget);

      // 长按刚发送的消息弹出消息菜单并验证翻译占位事件
      await tester.longPress(find.text('你好 Flutter'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('em_msg_action_copy')), findsOneWidget);
      expect(find.byKey(const Key('em_msg_action_translate')), findsOneWidget);
      await tester.tap(find.byKey(const Key('em_msg_action_translate')));
      await tester.pumpAndSettle();
      expect(unavailableFeatures, contains(FeatureIds.messageTranslate));

      // 展开 4×2 加号分页网格并点击后续期功能（快捷回复）
      await tester.tap(find.byKey(const Key('em_chat_plus_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('em_composer_plus_grid')), findsOneWidget);

      await tester.tap(find.byKey(const Key('em_plus_action_quickReply')));
      await tester.pumpAndSettle();
      expect(unavailableFeatures, contains(FeatureIds.quickReply));
    });

    testWidgets('添加好友页调用 contact.searchUser 真搜索并支持附言发申请', (tester) async {
      final kit = EmKit.instance;
      kit.setup(null);
      kit.override(Ops.contactSearchUser, (ContactSearchUserInput input) async {
        return const ContactSearchUserOutput(
          items: [User(userId: 'bob_real', nickname: '真实鲍勃')],
        );
      });

      await tester.pumpWidget(const MaterialApp(home: EmAddContactPage()));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('em_add_contact_search_field')),
        'bob',
      );
      await tester.tap(find.byKey(const Key('em_add_contact_search_btn')));
      await tester.pumpAndSettle();

      expect(find.text('真实鲍勃'), findsOneWidget);
      await tester.tap(find.byKey(const Key('em_search_add_bob_real')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('em_add_contact_reason')),
        '你好，请通过验证',
      );
      await tester.tap(find.byKey(const Key('em_add_contact_send_confirm')));
      await tester.pumpAndSettle();

      expect(find.text('已申请'), findsOneWidget);
    });

    testWidgets('发起群聊页支持输入群名与勾选好友多选建群', (tester) async {
      final kit = EmKit.instance;
      kit.setup(null);
      kit.dataLayer.setContacts(const [
        User(userId: 'u1', nickname: '成员一'),
        User(userId: 'u2', nickname: '成员二'),
      ]);

      await tester.pumpWidget(const MaterialApp(home: EmCreateGroupPage()));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('em_create_group_name_field')),
        '翡翠绿产品群',
      );
      await tester.tap(find.byKey(const Key('em_create_group_member_u1')));
      await tester.tap(find.byKey(const Key('em_create_group_member_u2')));
      await tester.pumpAndSettle();

      expect(find.text('创建(2)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('em_create_group_submit_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(EmChatPage), findsOneWidget);
      expect(find.text('翡翠绿产品群'), findsOneWidget);
    });

    testWidgets('好友申请列表同意申请后自动写入联系人列表', (tester) async {
      final kit = EmKit.instance;
      kit.setup(null);

      kit.dataLayer.upsertContactRequest(
        const ContactRequest(
          userId: 'charlie',
          nickname: '查理',
          reason: '我是查理',
          timestamp: 1000,
          status: ContactRequestStatus.pending,
        ),
      );

      await tester.pumpWidget(const MaterialApp(home: EmContactRequestListPage()));
      await tester.pumpAndSettle();

      expect(find.text('查理'), findsOneWidget);
      await tester.tap(find.byKey(const Key('em_req_accept_charlie')));
      await tester.pumpAndSettle();

      expect(find.text('已同意'), findsOneWidget);
      expect(kit.dataLayer.isContact('charlie'), isTrue);
    });

    testWidgets('群列表、群详情与群成员页面正常渲染', (tester) async {
      final kit = EmKit.instance;
      kit.setup(null);

      kit.dataLayer.setGroups([
        const Group(
          groupId: 'g100',
          name: 'Flutter 开发群',
          description: '一期联调群',
          ownerId: 'owner_1',
          memberCount: 2,
        ),
      ]);
      kit.dataLayer.setGroupMembers('g100', const [
        GroupMember(groupId: 'g100', userId: 'owner_1', role: GroupMemberRole.owner),
        GroupMember(groupId: 'g100', userId: 'member_2', role: GroupMemberRole.member),
      ]);

      await tester.pumpWidget(
        const MaterialApp(home: EmGroupDetailPage(groupId: 'g100')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Flutter 开发群'), findsOneWidget);
      await tester.tap(find.byKey(const Key('em_group_members_tile')));
      await tester.pumpAndSettle();

      expect(find.byType(EmGroupMemberListPage), findsOneWidget);
      expect(find.text('群主'), findsOneWidget);
      expect(find.text('成员'), findsOneWidget);
    });
  });
}
