import 'package:emkit/emkit.dart';
import 'package:emkit_translate/emkit_translate.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    EmKit.instance.reset();
  });

  testWidgets('EmTranslatePlugin 支持自定义 translateProvider 渲染译文卡片并支持收起',
      (tester) async {
    EmKit.instance.setup(
      null,
      EmKitConfig(
        plugins: [
          EmTranslatePlugin(
            targetLanguage: 'zh-Hans',
            translateProvider: (text, lang) async => '【中文译文】$text',
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: EmChatPage(
          conversationId: 'bob',
          conversationType: ConversationType.single,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final now = DateTime.now().millisecondsSinceEpoch;
    EmKit.instance.dataLayer.upsertMessage(
      Message(
        messageId: 'm-trans-1',
        localId: 'm-trans-1',
        conversationId: 'bob',
        conversationType: ConversationType.single,
        from: 'bob',
        to: 'me',
        type: MessageType.text,
        text: 'Hello World',
        timestamp: now,
        localTimestamp: now,
        status: MessageStatus.received,
        direction: MessageDirection.receive,
        ext: const {},
      ),
    );

    // 1. 执行翻译 Op
    final out = await EmKit.instance.run(
      Ops.messageTranslate,
      const MessageTranslateInput(
        messageId: 'm-trans-1',
        targetLanguages: ['zh-Hans'],
      ),
    );
    expect(out.result.translatedText, '【中文译文】Hello World');
    await tester.pumpAndSettle();

    // 2. 验证气泡下方译文卡片渲染
    expect(
      find.byKey(const Key('em_translation_card_m-trans-1')),
      findsOneWidget,
    );
    expect(find.text('【中文译文】Hello World'), findsOneWidget);

    // 3. 点击收起按钮隐藏译文卡片
    await tester.tap(find.byKey(const Key('em_translation_collapse_m-trans-1')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('em_translation_card_m-trans-1')),
      findsNothing,
    );
  });

  test('EmTranslatePlugin 无 provider 且无 SDK 时优雅发出 feedback 提示', () async {
    final feedbacks = <String>[];
    EmKit.instance.events.on(EventNames.feedback, (e) {
      final p = e.payload as FeedbackPayload?;
      if (p != null) feedbacks.add(p.messageKey);
    });

    EmKit.instance.setup(
      null,
      EmKitConfig(plugins: [EmTranslatePlugin()]),
    );

    await expectLater(
      () => EmKit.instance.run(
        Ops.messageTranslate,
        const MessageTranslateInput(
          messageId: 'missing',
          targetLanguages: ['zh-Hans'],
        ),
      ),
      throwsStateError,
    );
    expect(feedbacks, isNotEmpty);
  });
}
