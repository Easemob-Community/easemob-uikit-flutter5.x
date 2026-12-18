import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:emkit/emkit.dart';

// ---- 测试辅助：宿主自定义页面（T5 用） ----

class HostComposePage extends StatelessWidget {
  final void Function(String) onComplete;
  const HostComposePage({super.key, required this.onComplete});

  @override
  Widget build(BuildContext context) {
    return PopScope<dynamic>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(null); // 直接关闭 → back
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Host Compose')),
        body: Center(
          child: ElevatedButton(
            key: const Key('host_complete_btn'),
            onPressed: () => onComplete('from host'),
            child: const Text('完成'),
          ),
        ),
      ),
    );
  }
}

// ---- 测试工具函数 ----

/// 构造测试 App，注入 navigatorKey 和 kit。
Widget buildApp(GlobalKey<NavigatorState> key, Kit kit) {
  return MaterialApp(
    navigatorKey: key,
    home: GroupDetailPage(kit: kit, groupId: 'g1'),
  );
}

/// 模拟系统返回（Android 返回键 / 手势）。
Future<void> systemBack(WidgetTester tester, GlobalKey<NavigatorState> key) async {
  await key.currentState!.maybePop();
  await tester.pumpAndSettle();
}

void main() {
  // ============================================================
  // T1 默认流程
  // ============================================================
  testWidgets('T1 默认流程：点击成员 → FakeSdk 被调用一次；on 收到输出；页面栈回到群详情',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    final fakeSdk = FakeSdk();
    final kit = Kit(navigatorKey: key, fakeSdk: fakeSdk);

    String? capturedRequestId;
    kit.on<SendRequestInput, SendRequestOutput>(
      ContactOps.sendRequest,
      (input, output) => capturedRequestId = output.requestId,
    );

    await tester.pumpWidget(buildApp(key, kit));

    // 点击成员按钮
    await tester.tap(find.byKey(const Key('member_btn')));
    await tester.pumpAndSettle();

    // FakeSdk 被调用一次，reason 为 null
    expect(fakeSdk.calls, hasLength(1));
    expect(fakeSdk.calls.first.reason, isNull);

    // on 监听器收到输出
    expect(capturedRequestId, isNotNull);

    // 页面栈回到群详情（无额外页面）
    expect(find.byType(GroupDetailPage), findsOneWidget);
    expect(find.byType(UserProfilePage), findsNothing);
    expect(find.byType(RequestComposePage), findsNothing);
  });

  // ============================================================
  // T2 插入步骤
  // ============================================================
  testWidgets(
    'T2 插入步骤：userProfile → requestCompose → send；FakeSdk 收到 reason "hi"',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = Kit(navigatorKey: key, fakeSdk: fakeSdk);

      // 在 send 之前插入 userProfile 和 requestCompose
      kit.flows.contactAdd.insertBefore('send', kit.makeRequestComposeStep());
      kit.flows.contactAdd.insertBefore('requestCompose', kit.makeUserProfileStep());

      await tester.pumpWidget(buildApp(key, kit));

      // 点击成员 → userProfile 出现
      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(UserProfilePage), findsOneWidget);

      // 点"加好友" → requestCompose 出现
      await tester.tap(find.byKey(const Key('add_friend_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(RequestComposePage), findsOneWidget);

      // 输入 "hi" → 点"发送"
      await tester.enterText(find.byKey(const Key('reason_field')), 'hi');
      await tester.tap(find.byKey(const Key('send_btn')));
      await tester.pumpAndSettle();

      // FakeSdk 收到 reason "hi"
      expect(fakeSdk.calls, hasLength(1));
      expect(fakeSdk.calls.first.reason, equals('hi'));

      // 页面栈回到群详情
      expect(find.byType(GroupDetailPage), findsOneWidget);
      expect(find.byType(UserProfilePage), findsNothing);
      expect(find.byType(RequestComposePage), findsNothing);
    },
  );

  // ============================================================
  // T3 返回语义
  // ============================================================
  testWidgets(
    'T3 返回语义：草稿保留；连续 back → 流程取消；FakeSdk 未被调用',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = Kit(navigatorKey: key, fakeSdk: fakeSdk);

      kit.flows.contactAdd.insertBefore('send', kit.makeRequestComposeStep());
      kit.flows.contactAdd.insertBefore('requestCompose', kit.makeUserProfileStep());

      await tester.pumpWidget(buildApp(key, kit));

      // 进入流程 → userProfile
      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();

      // 点"加好友" → requestCompose
      await tester.tap(find.byKey(const Key('add_friend_btn')));
      await tester.pumpAndSettle();

      // 输入 "draft"
      await tester.enterText(find.byKey(const Key('reason_field')), 'draft');

      // 系统返回 → 保存草稿，回到 userProfile
      await systemBack(tester, key);
      expect(find.byType(UserProfilePage), findsOneWidget);

      // 再点"加好友" → requestCompose（应显示 "draft"）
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

      // FakeSdk 未被调用
      expect(fakeSdk.calls, isEmpty);

      // 页面栈回到群详情
      expect(find.byType(GroupDetailPage), findsOneWidget);
      expect(find.byType(UserProfilePage), findsNothing);
    },
  );

  // ============================================================
  // T4 拦截
  // ============================================================
  testWidgets(
    'T4 拦截：intercept 改 reason 为原值+" [via demo]"；拦截器拿到 requestId',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = Kit(navigatorKey: key, fakeSdk: fakeSdk);

      kit.flows.contactAdd.insertBefore('send', kit.makeRequestComposeStep());
      kit.flows.contactAdd.insertBefore('requestCompose', kit.makeUserProfileStep());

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

      // FakeSdk 收到改过的 reason
      expect(fakeSdk.calls, hasLength(1));
      expect(fakeSdk.calls.first.reason, equals('hello [via demo]'));

      // 拦截器拿到 requestId
      expect(interceptedRequestId, isNotNull);
    },
  );

  // ============================================================
  // T5 宿主页面替换步骤
  // ============================================================
  testWidgets(
    'T5 宿主页面替换步骤：replace requestCompose；宿主页面 complete("from host")；FakeSdk 收到 "from host"',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = Kit(navigatorKey: key, fakeSdk: fakeSdk);

      kit.flows.contactAdd.insertBefore('send', kit.makeRequestComposeStep());
      kit.flows.contactAdd.insertBefore('requestCompose', kit.makeUserProfileStep());

      // 用宿主页面替换 requestCompose
      kit.flows.contactAdd.replace(
        'requestCompose',
        FlowStep('requestCompose', (ctx) async {
          final result = await kit.presentForResult<String>(
            (complete) => HostComposePage(onComplete: complete),
          );
          if (result.isOk) {
            ctx.data['reason'] = result.value;
          }
          return result;
        }),
      );

      await tester.pumpWidget(buildApp(key, kit));

      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(UserProfilePage), findsOneWidget);

      await tester.tap(find.byKey(const Key('add_friend_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(HostComposePage), findsOneWidget);

      await tester.tap(find.byKey(const Key('host_complete_btn')));
      await tester.pumpAndSettle();

      expect(fakeSdk.calls, hasLength(1));
      expect(fakeSdk.calls.first.reason, equals('from host'));

      expect(find.byType(GroupDetailPage), findsOneWidget);
      expect(find.byType(HostComposePage), findsNothing);
    },
  );

  // ============================================================
  // T6 替换数据操作
  // ============================================================
  testWidgets(
    'T6 替换数据操作：override contact.sendRequest → FakeSdk 未被调用；on 收到 requestId "host-1"',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = Kit(navigatorKey: key, fakeSdk: fakeSdk);

      String? capturedRequestId;
      kit.on<SendRequestInput, SendRequestOutput>(
        ContactOps.sendRequest,
        (input, output) => capturedRequestId = output.requestId,
      );

      kit.override<SendRequestInput, SendRequestOutput>(
        ContactOps.sendRequest,
        (input, ctx) async => const SendRequestOutput(requestId: 'host-1'),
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
    'T7 意图改绑：bind groupMember.tap → 宿主 handler 收到 payload；流程未运行；FakeSdk 未被调用',
    (tester) async {
      final key = GlobalKey<NavigatorState>();
      final fakeSdk = FakeSdk();
      final kit = Kit(navigatorKey: key, fakeSdk: fakeSdk);

      GroupMemberPayload? capturedPayload;
      kit.intents.bind<GroupMemberPayload>(
        ContactIntents.groupMemberTap,
        (payload) => capturedPayload = payload,
      );

      await tester.pumpWidget(buildApp(key, kit));

      await tester.tap(find.byKey(const Key('member_btn')));
      await tester.pumpAndSettle();

      // 宿主 handler 收到 payload
      expect(capturedPayload, isNotNull);
      expect(capturedPayload!.groupId, equals('g1'));
      expect(capturedPayload!.userId, equals('user-1'));

      // 流程未运行
      expect(fakeSdk.calls, isEmpty);
      expect(find.byType(UserProfilePage), findsNothing);
    },
  );
}
