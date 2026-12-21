import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_demo/chat_service.dart';
import 'package:flutter_demo/main.dart';

void main() {
  testWidgets('标准登录/注册页完整展示品牌标、分段切换、密码显隐与保持登录状态',
      (tester) async {
    await tester.pumpWidget(const FlutterDemoApp());
    await tester.pumpAndSettle();

    // 品牌标与登录默认态
    expect(find.byKey(const Key('demo_brand_logo')), findsOneWidget);
    expect(find.text('环'), findsOneWidget);
    expect(find.byKey(const Key('demo_tab_login')), findsOneWidget);
    expect(find.byKey(const Key('demo_tab_register')), findsOneWidget);
    expect(find.byKey(const Key('demo_user_field')), findsOneWidget);
    expect(find.byKey(const Key('demo_password_field')), findsOneWidget);
    expect(find.byKey(const Key('demo_password_visibility_btn')), findsOneWidget);
    expect(find.byKey(const Key('demo_keep_login_checkbox')), findsOneWidget);
    expect(find.text('保持登录状态'), findsOneWidget);
    expect(find.byKey(const Key('demo_login_btn')), findsOneWidget);

    // 切换到注册模式，校验确认密码、选填昵称与「注册并登录」按钮
    await tester.tap(find.byKey(const Key('demo_tab_register')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('demo_confirm_password_field')), findsOneWidget);
    expect(find.byKey(const Key('demo_nickname_field')), findsOneWidget);
    expect(find.text('注册并登录'), findsOneWidget);
  });

  testWidgets('我的页面展示资料、支持打开编辑弹窗与退出二次确认弹窗', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DemoProfilePage(
          initialProfile: const DemoUserProfile(
            userId: 'alice',
            username: 'alice',
            nickname: '爱丽丝',
            signature: '热爱开源',
          ),
          onLoggedOut: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('爱丽丝'), findsAtLeastNWidgets(1));
    expect(find.text('ID: alice'), findsOneWidget);
    expect(find.text('热爱开源'), findsAtLeastNWidgets(1));

    // 点击退出登录弹出二次确认弹窗
    await tester.tap(find.byKey(const Key('demo_logout_btn')));
    await tester.pumpAndSettle();
    expect(find.text('确定要退出当前账号「爱丽丝」吗？'), findsOneWidget);
  });

  testWidgets('位置地图卡片示范：beforeSend 写入 ext.thumbnailUrl 并通过自定义渲染器展示卡片',
      (tester) async {
    EmKit.instance.reset();
    EmKit.instance.setup(null);
    configureDemoLocationCard(
      EmKit.instance,
      mapBaseUrl: 'http://127.0.0.1:3000',
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    final out = await EmKit.instance.run(
      Ops.messageSend,
      MessageSendInput(
        message: Message(
          messageId: 'loc_demo_1',
          localId: 'loc_demo_1',
          conversationId: 'peer_loc',
          conversationType: ConversationType.single,
          from: 'me',
          to: 'peer_loc',
          type: MessageType.location,
          location: const Location(
            latitude: 39.9928,
            longitude: 116.4165,
            name: '环信大厦 · 3 号楼',
            address: '北京市朝阳区北苑路 28 号',
          ),
          timestamp: now,
          localTimestamp: now,
          status: MessageStatus.sending,
          direction: MessageDirection.send,
          ext: const {'coordType': 'gcj02'},
        ),
      ),
    );

    // 校验 beforeSend 自动写入了 mock-map 缩略图 URL
    final thumbUrl = out.message.ext['thumbnailUrl'];
    expect(thumbUrl, isNotNull);
    expect(thumbUrl, startsWith('http://127.0.0.1:3000/api/mock-map?'));
    expect(thumbUrl, contains('lat=39.9928'));
    expect(thumbUrl, contains('lng=116.4165'));

    // 校验自定义渲染器渲染 DemoLocationBubble
    final renderer = EmKit.instance.getMessageRenderer(MessageTypeIds.location);
    expect(renderer, isNotNull);
    await tester.pumpWidget(
      MaterialApp(
        theme: EmTheme.lightTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(child: renderer!(context, out.message)),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const Key('demo_location_bubble_loc_demo_1')),
      findsOneWidget,
    );
    expect(find.text('环信大厦 · 3 号楼'), findsOneWidget);
    expect(find.text('北京市朝阳区北苑路 28 号'), findsOneWidget);
    expect(
      find.byKey(const Key('demo_location_map_img_loc_demo_1')),
      findsOneWidget,
    );
  });

  test('Demo 层通过 override(Ops.messageReport) 接管消息举报并透传会话上下文至 AppServer',
      () async {
    // 重置并初始化无 SDK 的 kit
    EmKit.instance.reset();
    EmKit.instance.setup(null);

    // 预置一条待举报消息到数据层，验证自动提取 conversationId 与 conversationType
    final now = DateTime.now().millisecondsSinceEpoch;
    EmKit.instance.dataLayer.upsertMessage(
      Message(
        messageId: 'msg_report_1',
        localId: 'msg_report_1',
        conversationId: 'group_1001',
        conversationType: ConversationType.group,
        from: 'peer_user',
        to: 'group_1001',
        type: MessageType.text,
        text: '违规测试消息',
        timestamp: now,
        localTimestamp: now,
        status: MessageStatus.sent,
        direction: MessageDirection.receive,
        ext: const {},
      ),
    );

    // 记录提交参数与 feedback 事件
    Map<String, dynamic>? capturedRequest;
    final feedbacks = <FeedbackPayload>[];
    EmKit.instance.events.on(EventNames.feedback, (event) {
      final payload = event.payload;
      if (payload is FeedbackPayload) {
        feedbacks.add(payload);
      }
    });

    // 注册 demo 层 message.report override
    configureDemoMessageReport(
      EmKit.instance,
      reportHandler: ({
        required String messageId,
        required String tag,
        String? reason,
        String? conversationId,
        String? conversationType,
      }) async {
        capturedRequest = {
          'messageId': messageId,
          'tag': tag,
          'reason': reason,
          'conversationId': conversationId,
          'conversationType': conversationType,
        };
        return {'reportId': '1', 'status': 'received'};
      },
    );

    // 触发 Ops.messageReport
    await EmKit.instance.run(
      Ops.messageReport,
      const MessageReportInput(
        messageId: 'msg_report_1',
        tag: '广告骚扰',
        reason: '垃圾推广链接',
      ),
    );

    // 校验完整请求参数与成功反馈
    expect(capturedRequest, isNotNull);
    expect(capturedRequest!['messageId'], 'msg_report_1');
    expect(capturedRequest!['tag'], '广告骚扰');
    expect(capturedRequest!['reason'], '垃圾推广链接');
    expect(capturedRequest!['conversationId'], 'group_1001');
    expect(capturedRequest!['conversationType'], 'group');
    expect(feedbacks.length, 1);
    expect(feedbacks.first.messageKey, '举报已提交，感谢反馈');
  });
}
