import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:emkit/emkit.dart';

// ---- 测试工具 ----

/// 在每个用例前初始化 kit 单例。
Kit setupKit(GlobalKey<NavigatorState> key, FakeSdk fakeSdk) {
  final kit = Kit.instance;
  kit.configure(
    adapter: FlutterNavAdapter(navigatorKey: key),
    fakeSdk: fakeSdk,
  );
  return kit;
}

Widget buildApp(GlobalKey<NavigatorState> key, Kit kit) {
  return MaterialApp(
    navigatorKey: key,
    home: GroupDetailPage(kit: kit, groupId: 'g1'),
  );
}

/// 模拟系统返回：通过 navigatorKey.maybePop()，
/// 页面无 canPop=false 时自然 pop with null；适配层识别为 back。
Future<void> systemBack(WidgetTester tester, GlobalKey<NavigatorState> key) async {
  await key.currentState!.maybePop();
  await tester.pumpAndSettle();
}

// ---- 宿主自定义页面（T5 用）----

class HostComposePage extends StatelessWidget {
  final void Function(String) onComplete;
  const HostComposePage({super.key, required this.onComplete});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Host Compose')),
      body: Center(
        child: ElevatedButton(
          key: const Key('host_complete_btn'),
          onPressed: () => onComplete('from host'),
          child: const Text('完成'),
        ),
      ),
    );
  }
}

// ---- 设置两步流程（T2–T5 共用）----

void setupTwoStepFlow(Kit kit) {
  kit.flows.contactAdd.insertBefore('send', kit.makeRequestComposeStep());
  kit.flows.contactAdd.insertBefore('requestCompose', kit.makeUserProfileStep());
}

void main() {
  // ============================================================
  // T1 默认流程
  // ============================================================
  testWidgets('T1 默认流程：点击成员 → FakeSdk 被调用一次；on 收到输出；页面栈回到群详情',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    final fakeSdk = FakeSdk();
    final kit = setupKit(key, fakeSdk);

    String? capturedRequestId;
    kit.on<SendRequestInput, SendRequestOutput>(
      ContactOps.sendRequest,
      (input, output) => capturedRequestId = output.requestId,
    );

    await tester.pumpWidget(buildApp(key, kit));
    await tester.tap(find.byKey(const Key('member_btn')));
    await tester.pumpAndSettle();

    expect(fakeSdk.calls, hasLength(1));
    expect(fakeSdk.calls.first.reason, isNull);
    expect(capturedRequestId, isNotNull);
    expect(find.byType(GroupDetailPage), findsOneWidget);
    expect(find.byType(UserProfilePage), findsNothing);
  });

  // ============================================================
  // T2 插入步骤
  // ============================================================
  testWidgets(
    'T2 插入步骤：userProfile → requestCompose → send；FakeSdk 收到 reason "hi"',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);
      setupTwoStepFlow(kit);

      await tester.pumpWidget(buildApp(key, kit));

      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(UserProfilePage), findsOneWidget);

      await tester.tap(find.byKey(const Key('add_friend_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(RequestComposePage), findsOneWidget);

      await tester.enterText(find.byKey(const Key('reason_field')), 'hi');
      await tester.tap(find.byKey(const Key('send_btn')));
      await tester.pumpAndSettle();

      expect(fakeSdk.calls, hasLength(1));
      expect(fakeSdk.calls.first.reason, equals('hi'));
      expect(find.byType(GroupDetailPage), findsOneWidget);
      expect(find.byType(RequestComposePage), findsNothing);
    },
  );

  // ============================================================
  // T3 返回语义
  // ============================================================
  testWidgets(
    'T3 返回语义：草稿保留（onDraftChange 机制）；连续 back → 流程取消；FakeSdk 未被调用',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);
      setupTwoStepFlow(kit);

      await tester.pumpWidget(buildApp(key, kit));

      // 进入流程 → userProfile
      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();

      // 点"加好友" → requestCompose
      await tester.tap(find.byKey(const Key('add_friend_btn')));
      await tester.pumpAndSettle();

      // 输入 "draft"（触发 onDraftChange → data.reason = "draft"）
      await tester.enterText(find.byKey(const Key('reason_field')), 'draft');

      // 系统返回 → pop with null → 适配层返回 back → 流程回到 userProfile
      await systemBack(tester, key);
      expect(find.byType(UserProfilePage), findsOneWidget);

      // 再点"加好友" → requestCompose（以 data.reason 为初始值）
      await tester.tap(find.byKey(const Key('add_friend_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(RequestComposePage), findsOneWidget);

      // 验证草稿保留
      final field = tester.widget<TextField>(find.byKey(const Key('reason_field')));
      expect(field.controller!.text, equals('draft'));

      // 连续系统返回两次 → 流程取消
      await systemBack(tester, key); // requestCompose → userProfile
      expect(find.byType(UserProfilePage), findsOneWidget);

      await systemBack(tester, key); // userProfile → 第一步 back = cancel
      await tester.pumpAndSettle();

      expect(fakeSdk.calls, isEmpty);
      expect(find.byType(GroupDetailPage), findsOneWidget);
      expect(find.byType(UserProfilePage), findsNothing);
    },
  );

  // ============================================================
  // T4 拦截
  // ============================================================
  testWidgets(
    'T4 拦截：intercept 改 reason；拦截器拿到 requestId',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);
      setupTwoStepFlow(kit);

      String? interceptedRequestId;
      kit.intercept<SendRequestInput, SendRequestOutput>(
        ContactOps.sendRequest,
        (input, next) async {
          final modified = SendRequestInput(
            userId: input.userId,
            reason: '${input.reason ?? ''} [via demo]',
          );
          final output = await next(modified);
          interceptedRequestId = output.requestId;
          return output;
        },
      );

      await tester.pumpWidget(buildApp(key, kit));

      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add_friend_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('reason_field')), 'hello');
      await tester.tap(find.byKey(const Key('send_btn')));
      await tester.pumpAndSettle();

      expect(fakeSdk.calls, hasLength(1));
      expect(fakeSdk.calls.first.reason, equals('hello [via demo]'));
      expect(interceptedRequestId, isNotNull);
    },
  );

  // ============================================================
  // T5 宿主页面替换步骤
  // ============================================================
  testWidgets(
    'T5 宿主页面替换步骤：complete("from host") → FakeSdk 收到 "from host"',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);
      setupTwoStepFlow(kit);

      kit.flows.contactAdd.replace(
        'requestCompose',
        EmStep('requestCompose', (session) async {
          final data = session.data as ContactAddData;
          final result = await kit.presentForResult<String>(
            (complete) => HostComposePage(onComplete: complete),
          );
          if (result.isOk) data.reason = result.value;
          return result;
        }),
      );

      await tester.pumpWidget(buildApp(key, kit));

      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add_friend_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(HostComposePage), findsOneWidget);

      await tester.tap(find.byKey(const Key('host_complete_btn')));
      await tester.pumpAndSettle();

      expect(fakeSdk.calls, hasLength(1));
      expect(fakeSdk.calls.first.reason, equals('from host'));
      expect(find.byType(GroupDetailPage), findsOneWidget);
    },
  );

  // ============================================================
  // T6 替换数据操作
  // ============================================================
  testWidgets(
    'T6 替换数据操作：override → FakeSdk 未被调用；on 收到 "host-1"',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);

      String? capturedRequestId;
      kit.on<SendRequestInput, SendRequestOutput>(
        ContactOps.sendRequest,
        (input, output) => capturedRequestId = output.requestId,
      );

      kit.override<SendRequestInput, SendRequestOutput>(
        ContactOps.sendRequest,
        (input) async => const SendRequestOutput(requestId: 'host-1'),
      );

      await tester.pumpWidget(buildApp(key, kit));
      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();

      expect(fakeSdk.calls, isEmpty);
      expect(capturedRequestId, equals('host-1'));
    },
  );

  // ============================================================
  // T7 意图改绑
  // ============================================================
  testWidgets(
    'T7 意图改绑：宿主 handler 收到 payload；流程未运行；FakeSdk 未被调用',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);

      GroupMemberPayload? capturedPayload;
      kit.intents.bind<GroupMemberPayload>(
        ContactIntents.groupMemberTap,
        (payload) => capturedPayload = payload,
      );

      await tester.pumpWidget(buildApp(key, kit));
      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();

      expect(capturedPayload, isNotNull);
      expect(capturedPayload!.groupId, equals('g1'));
      expect(capturedPayload!.userId, equals('user-1'));
      expect(fakeSdk.calls, isEmpty);
      expect(find.byType(UserProfilePage), findsNothing);
    },
  );

  // ============================================================
  // T9 流程结束事件
  // ============================================================
  testWidgets(
    'T9a flow.completed：T1 配置下，流程完成后收到 completed 事件',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);

      FlowEvent? received;
      kit.onFlowEvent((e) => received = e);

      await tester.pumpWidget(buildApp(key, kit));
      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();

      expect(received, isNotNull);
      expect(received!.isCompleted, isTrue);
      expect(received!.flowName, equals('contact.add'));
    },
  );

  testWidgets(
    'T9b flow.cancelled：T3 配置下，流程取消后收到 cancelled 事件',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);
      setupTwoStepFlow(kit);

      FlowEvent? received;
      kit.onFlowEvent((e) => received = e);

      await tester.pumpWidget(buildApp(key, kit));

      // 触发流程 → userProfile → 系统返回（第一步 back = cancel）
      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();
      await systemBack(tester, key);
      await tester.pumpAndSettle();

      expect(received, isNotNull);
      expect(received!.isCancelled, isTrue);
      expect(received!.flowName, equals('contact.add'));
    },
  );

  testWidgets(
    'T9c flow.failed：FakeSdk 抛错时收到 failed 事件',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);

      // override 让 sendRequest 抛异常
      kit.override<SendRequestInput, SendRequestOutput>(
        ContactOps.sendRequest,
        (input) async => throw Exception('sdk error'),
      );

      FlowEvent? received;
      kit.onFlowEvent((e) => received = e);

      await tester.pumpWidget(buildApp(key, kit));
      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();

      expect(received, isNotNull);
      expect(received!.isFailed, isTrue);
      expect(received!.error.toString(), contains('sdk error'));
    },
  );

  // ============================================================
  // T10 会话清理
  // ============================================================
  testWidgets(
    'T10 会话清理：流程结束后会话表为空',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);

      await tester.pumpWidget(buildApp(key, kit));

      // 完成流程
      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();
      expect(kit.sessions, isEmpty);
    },
  );

  testWidgets(
    'T10b 会话清理（取消）：流程取消后会话表为空',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = setupKit(key, fakeSdk);
      setupTwoStepFlow(kit);

      await tester.pumpWidget(buildApp(key, kit));

      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();
      await systemBack(tester, key); // 第一步 back = cancel
      await tester.pumpAndSettle();

      expect(kit.sessions, isEmpty);
    },
  );
}
