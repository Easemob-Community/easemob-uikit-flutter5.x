import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';

/// 构造测试用文本消息
Message _makeTextMessage({
  required String id,
  required String convId,
  String from = 'me',
  String text = 'hello',
  MessageDirection direction = MessageDirection.send,
  ConversationType convType = ConversationType.single,
}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  return Message(
    messageId: id,
    localId: id,
    conversationId: convId,
    conversationType: convType,
    from: from,
    to: convId,
    type: MessageType.text,
    text: text,
    timestamp: now,
    localTimestamp: now,
    status: direction == MessageDirection.send
        ? MessageStatus.sent
        : MessageStatus.received,
    direction: direction,
    ext: const {},
  );
}

void main() {
  setUp(() {
    EmKit.instance.reset();
  });

  testWidgets('同一插槽注册多个渲染器时按顺序叠加，不互相覆盖', (tester) async {
    EmKit.instance.setup(null);
    EmKit.instance.registerSlot<String>(
      SlotIds.chatBanner,
      (context, convId, _) => const Text('横幅A'),
    );
    EmKit.instance.registerSlot<String>(
      SlotIds.chatBanner,
      (context, convId, _) => const Text('横幅B'),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: EmChatPage(
          conversationId: 'alice',
          conversationType: ConversationType.single,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('横幅A'), findsOneWidget);
    expect(find.text('横幅B'), findsOneWidget);
  });

  testWidgets('builtin.quote：引用预览条 + beforeSend 写入 msgQuote + 气泡顶引用块点击高亮',
      (tester) async {
    EmKit.instance.setup(null);
    final orig = _makeTextMessage(
      id: 'm-orig',
      convId: 'alice',
      from: 'alice',
      text: '原消息内容',
      direction: MessageDirection.receive,
    );
    EmKit.instance.dataLayer.activateMessageWindow(
      'alice',
      ConversationType.single,
    );
    EmKit.instance.dataLayer.upsertMessage(orig);

    // 1. 触发引用状态并验证输入框上方预览条
    EmKit.instance.dataLayer.quotingMessage.value = orig;
    await tester.pumpWidget(
      const MaterialApp(
        home: EmChatPage(
          conversationId: 'alice',
          conversationType: ConversationType.single,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('em_quote_preview_bar')), findsOneWidget);

    // 2. 发送回复消息，验证 beforeSend 自动写入 msgQuote 并清空引用条
    final replyOut = await EmKit.instance.run(
      Ops.messageSend,
      MessageSendInput(
        message: _makeTextMessage(
          id: 'm-reply',
          convId: 'alice',
          text: '收到！',
        ),
      ),
    );
    expect(replyOut.message.ext['msgQuote'], isNotNull);
    expect(replyOut.message.quote?.msgId, 'm-orig');
    expect(EmKit.instance.dataLayer.quotingMessage.value, isNull);

    await tester.pumpAndSettle();
    // 3. 验证气泡顶引用块渲染与点击高亮原消息
    final quoteBlock = find.byKey(Key('em_quote_block_${replyOut.message.messageId}'));
    expect(quoteBlock, findsOneWidget);
    await tester.tap(quoteBlock);
    await tester.pump();
    expect(EmKit.instance.dataLayer.highlightedMessageId.value, 'm-orig');
    // 等待高亮定时器自然结束，避免测试框架 pending timer 告警
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('builtin.edit：编辑己方文本消息并展示「已编辑」标注及派发事件',
      (tester) async {
    final editedEvents = <MessageEditedPayload>[];
    EmKit.instance.events.on(EventNames.messageEdited, (e) {
      if (e.payload is MessageEditedPayload) {
        editedEvents.add(e.payload as MessageEditedPayload);
      }
    });
    EmKit.instance.setup(null);

    await tester.pumpWidget(
      const MaterialApp(
        home: EmChatPage(
          conversationId: 'alice',
          conversationType: ConversationType.single,
        ),
      ),
    );
    await tester.pumpAndSettle();

    EmKit.instance.dataLayer.upsertMessage(
      _makeTextMessage(id: 'm-edit-1', convId: 'alice', text: '旧文案'),
    );

    final out = await EmKit.instance.run(
      Ops.messageEdit,
      const MessageEditInput(messageId: 'm-edit-1', text: '新文案'),
    );
    expect(out.message.text, '新文案');
    expect(out.message.isEdited, isTrue);
    expect(editedEvents, hasLength(1));

    await tester.pumpAndSettle();
    expect(find.text('新文案'), findsOneWidget);
    expect(find.byKey(const Key('em_msg_edited_tag_m-edit-1')), findsOneWidget);
  });

  testWidgets('builtin.pin：置顶消息展示聊天页横幅并可进入置顶列表页取消置顶',
      (tester) async {
    final navKey = GlobalKey<NavigatorState>();
    EmKit.instance.setup(
      null,
      EmKitConfig(navAdapter: FlutterNavAdapter(navigatorKey: navKey)),
    );
    EmKit.instance.dataLayer.activateMessageWindow(
      'alice',
      ConversationType.single,
    );
    EmKit.instance.dataLayer.upsertMessage(
      _makeTextMessage(id: 'm-pin-1', convId: 'alice', text: '重要通知'),
    );

    await EmKit.instance.run(
      Ops.messagePin,
      const MessagePinInput(messageId: 'm-pin-1'),
    );

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        home: const EmChatPage(
          conversationId: 'alice',
          conversationType: ConversationType.single,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 验证顶部置顶横幅
    expect(find.byKey(const Key('em_pinned_banner')), findsOneWidget);
    expect(find.text('1 条置顶'), findsOneWidget);

    // 点击横幅进入置顶列表页并取消置顶
    await tester.tap(find.byKey(const Key('em_pinned_banner')));
    await tester.pumpAndSettle();
    expect(find.byType(EmPinnedMessagesPage), findsOneWidget);

    await tester.tap(find.byKey(const Key('em_unpin_btn_m-pin-1')));
    await tester.pumpAndSettle();
    expect(EmKit.instance.dataLayer.getPinnedMessages('alice'), isEmpty);
  });

  testWidgets('builtin.forward：合并转发卡片渲染与点击查看聊天记录详情', (tester) async {
    final navKey = GlobalKey<NavigatorState>();
    EmKit.instance.setup(
      null,
      EmKitConfig(navAdapter: FlutterNavAdapter(navigatorKey: navKey)),
    );
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        home: const EmChatPage(
          conversationId: 'alice',
          conversationType: ConversationType.single,
        ),
      ),
    );
    await tester.pumpAndSettle();

    EmKit.instance.dataLayer.upsertMessages([
      _makeTextMessage(id: 'm-f1', convId: 'alice', text: '第一条记录'),
      _makeTextMessage(id: 'm-f2', convId: 'alice', text: '第二条记录'),
    ]);

    // 执行合并转发到当前会话以便直接验证渲染
    final out = await EmKit.instance.run(
      Ops.messageForwardCombine,
      const MessageForwardCombineInput(
        messageIds: ['m-f1', 'm-f2'],
        targets: [
          ForwardTarget(conversationId: 'alice', type: ConversationType.single),
        ],
        title: '群聊记录',
        summary: 'me: 第一条记录\nme: 第二条记录',
      ),
    );
    expect(out.messages, hasLength(1));
    final combineMsg = out.messages.first;
    expect(combineMsg.type, MessageType.combine);

    await tester.pumpAndSettle();

    final bubbleFinder =
        find.byKey(Key('em_combine_bubble_${combineMsg.messageId}'));
    expect(bubbleFinder, findsOneWidget);

    // 点击合并转发卡片打开聊天记录详情页
    await tester.tap(bubbleFinder);
    await tester.pumpAndSettle();
    expect(find.byType(EmCombineDetailPage), findsOneWidget);
    expect(find.text('第一条记录'), findsOneWidget);
    expect(find.text('第二条记录'), findsOneWidget);
  });

  test('Ops.messageReport 默认实现不调用 SDK，仅派发 feedback 提示宿主通过 override 接管', () async {
    // 初始化无 SDK 的 kit 实例
    EmKit.instance.setup(null);
    // 收集派发的 feedback 事件
    final feedbacks = <FeedbackPayload>[];
    EmKit.instance.events.on(EventNames.feedback, (event) {
      final payload = event.payload;
      if (payload is FeedbackPayload) {
        feedbacks.add(payload);
      }
    });

    // 直接执行默认 message.report Op
    await EmKit.instance.run(
      Ops.messageReport,
      const MessageReportInput(
        messageId: 'm-default-report-1',
        tag: '广告骚扰',
        reason: '测试默认提示',
      ),
    );

    // 校验仅派发提示宿主通过 override(Ops.messageReport) 接管的反馈事件
    expect(feedbacks.length, 1);
    expect(feedbacks.first.kind, 'info');
    expect(feedbacks.first.messageKey, contains('AppServer'));
    expect(feedbacks.first.messageKey, contains('override(Ops.messageReport)'));
  });

  testWidgets('builtin.report：举报页面选择原因并提交 Ops.messageReport', (tester) async {
    MessageReportInput? captured;
    EmKit.instance.setup(null);
    EmKit.instance.override(Ops.messageReport, (MessageReportInput input) async {
      captured = input;
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: EmReportMessagePage(messageId: 'm-bad-1'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('em_report_tag_广告骚扰')));
    await tester.enterText(
      find.byKey(const Key('em_report_reason_field')),
      '频繁发送垃圾链接',
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('em_report_submit_btn')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('em_report_submit_btn')));
    await tester.pumpAndSettle();

    expect(captured, isNotNull);
    expect(captured!.messageId, 'm-bad-1');
    expect(captured!.tag, '广告骚扰');
    expect(captured!.reason, '频繁发送垃圾链接');
  });
}
