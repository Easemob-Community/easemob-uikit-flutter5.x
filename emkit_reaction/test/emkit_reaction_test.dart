import 'package:emkit/emkit.dart';
import 'package:emkit_reaction/emkit_reaction.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    EmKit.instance.reset();
  });

  testWidgets('EmReactionPlugin 添加/移除表情回应并渲染气泡下方胶囊', (tester) async {
    EmKit.instance.setup(
      null,
      EmKitConfig(plugins: [EmReactionPlugin()]),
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

    final now = DateTime.now().millisecondsSinceEpoch;
    EmKit.instance.dataLayer.upsertMessage(
      Message(
        messageId: 'm-react-1',
        localId: 'm-react-1',
        conversationId: 'alice',
        conversationType: ConversationType.single,
        from: 'alice',
        to: 'me',
        type: MessageType.text,
        text: '测试表情回应',
        timestamp: now,
        localTimestamp: now,
        status: MessageStatus.received,
        direction: MessageDirection.receive,
        ext: const {},
      ),
    );

    // 1. 添加表情回应并验证胶囊展示
    await EmKit.instance.run(
      Ops.messageReactionAdd,
      const MessageReactionAddInput(messageId: 'm-react-1', reaction: '👍'),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('em_reaction_chip_m-react-1_👍')), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    // 2. 点击胶囊取消自己的回应
    await tester.tap(find.byKey(const Key('em_reaction_chip_m-react-1_👍')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('em_reaction_chip_m-react-1_👍')), findsNothing);
    expect(EmKit.instance.dataLayer.getReactions('m-react-1'), isEmpty);
  });
}
