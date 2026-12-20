import 'package:emkit/emkit.dart';
import 'package:emkit_thread/emkit_thread.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    EmKit.instance.reset();
  });

  testWidgets('EmThreadPlugin 创建群话题后渲染气泡下方入口条并支持打开话题列表与话题聊天页',
      (tester) async {
    final navKey = GlobalKey<NavigatorState>();
    EmKit.instance.setup(
      null,
      EmKitConfig(
        navAdapter: FlutterNavAdapter(navigatorKey: navKey),
        plugins: [EmThreadPlugin()],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        home: const EmChatPage(
          conversationId: 'group-1',
          conversationType: ConversationType.group,
          title: '研发群',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final now = DateTime.now().millisecondsSinceEpoch;
    EmKit.instance.dataLayer.upsertMessage(
      Message(
        messageId: 'm-thread-1',
        localId: 'm-thread-1',
        conversationId: 'group-1',
        conversationType: ConversationType.group,
        from: 'alice',
        to: 'group-1',
        type: MessageType.text,
        text: '讨论一下下周发布计划',
        timestamp: now,
        localTimestamp: now,
        status: MessageStatus.received,
        direction: MessageDirection.receive,
        ext: const {},
      ),
    );

    // 1. 创建话题并验证消息关联
    final out = await EmKit.instance.run(
      Ops.threadCreate,
      const ThreadCreateInput(
        groupId: 'group-1',
        messageId: 'm-thread-1',
        name: '发布计划讨论',
      ),
    );
    expect(out.thread.threadName, '发布计划讨论');
    await tester.pumpAndSettle();

    // 2. 验证气泡下方话题入口条
    final entryFinder =
        find.byKey(Key('em_thread_entry_${out.thread.threadId}'));
    expect(entryFinder, findsOneWidget);
    expect(find.text('发布计划讨论'), findsOneWidget);

    // 3. 点击入口条进入 EmThreadChatPage 并发送一条回复
    await tester.tap(entryFinder);
    await tester.pumpAndSettle();

    expect(find.byType(EmThreadChatPage), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('em_thread_chat_input')),
      '同意周三发版',
    );
    await tester.tap(find.byKey(const Key('em_thread_chat_send_btn')));
    await tester.pumpAndSettle();

    expect(find.text('同意周三发版'), findsOneWidget);
  });
}
