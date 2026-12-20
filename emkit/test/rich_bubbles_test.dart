import 'dart:async';
import 'dart:io';

import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    EmKit.instance.reset();
    EmKit.instance.setup(null);
  });

  group('居中时间分组条与格式化', () {
    test('formatEmChatGroupTimestamp 按今天/昨天/星期X/M月d日规则格式化', () {
      // 固定参考时间：2026-12-20（周日）15:30
      final ref = DateTime(2026, 12, 20, 15, 30);

      // 今天：HH:mm
      final todayMs = DateTime(2026, 12, 20, 9, 5).millisecondsSinceEpoch;
      expect(formatEmChatGroupTimestamp(todayMs, now: ref), '09:05');

      // 昨天：昨天 HH:mm
      final yesterdayMs = DateTime(2026, 12, 19, 21, 8).millisecondsSinceEpoch;
      expect(formatEmChatGroupTimestamp(yesterdayMs, now: ref), '昨天 21:08');

      // 3 天前（周四）：星期四 HH:mm
      final threeDaysAgoMs =
          DateTime(2026, 12, 17, 14, 20).millisecondsSinceEpoch;
      expect(formatEmChatGroupTimestamp(threeDaysAgoMs, now: ref), '星期四 14:20');

      // 10 天前：M月d日 HH:mm
      final tenDaysAgoMs =
          DateTime(2026, 12, 10, 8, 45).millisecondsSinceEpoch;
      expect(
        formatEmChatGroupTimestamp(tenDaysAgoMs, now: ref),
        '12月10日 08:45',
      );
    });

    testWidgets('EmChatPage 间隔 <= 5 分钟合并，> 5 分钟显示新的居中时间分组条',
        (tester) async {
      final base = DateTime.now()
          .subtract(const Duration(minutes: 20))
          .millisecondsSinceEpoch;

      await tester.pumpWidget(
        MaterialApp(
          theme: EmTheme.lightTheme(),
          home: const EmChatPage(
            conversationId: 'peer_time',
            conversationType: ConversationType.single,
            title: '时间测试',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 插入三条消息：m1（0分）、m2（+3分，不显示时间）、m3（+10分，显示时间）
      EmKit.instance.dataLayer.upsertMessages([
        Message(
          messageId: 'm1',
          localId: 'm1',
          conversationId: 'peer_time',
          conversationType: ConversationType.single,
          from: 'me',
          to: 'peer_time',
          type: MessageType.text,
          text: '第一条消息',
          timestamp: base,
          localTimestamp: base,
          status: MessageStatus.sent,
          direction: MessageDirection.send,
          ext: const {},
        ),
        Message(
          messageId: 'm2',
          localId: 'm2',
          conversationId: 'peer_time',
          conversationType: ConversationType.single,
          from: 'peer_time',
          to: 'me',
          type: MessageType.text,
          text: '3分钟内的回复',
          timestamp: base + 3 * 60 * 1000,
          localTimestamp: base + 3 * 60 * 1000,
          status: MessageStatus.received,
          direction: MessageDirection.receive,
          ext: const {},
        ),
        Message(
          messageId: 'm3',
          localId: 'm3',
          conversationId: 'peer_time',
          conversationType: ConversationType.single,
          from: 'me',
          to: 'peer_time',
          type: MessageType.text,
          text: '超过5分钟的新消息',
          timestamp: base + 10 * 60 * 1000,
          localTimestamp: base + 10 * 60 * 1000,
          status: MessageStatus.sent,
          direction: MessageDirection.send,
          ext: const {},
        ),
      ]);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('em_msg_time_m1')), findsOneWidget);
      expect(find.byKey(const Key('em_msg_time_m2')), findsNothing);
      expect(find.byKey(const Key('em_msg_time_m3')), findsOneWidget);
    });
  });

  group('微信风富媒体气泡（视频/文件/图片/语音）', () {
    testWidgets('视频三态气泡：发送方播放态、接收方待下载→下载中进度→下载完成播放态',
        (tester) async {
      // 创建一个临时本地文件模拟下载完成后的视频文件
      final tempDir = Directory.systemTemp.createTempSync('emkit_video_test_');
      final downloadedFile = File('${tempDir.path}/sample.mp4')
        ..writeAsBytesSync([0, 1, 2, 3]);
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final downloadCompleter = Completer<String>();
      // 覆盖附件下载 Op，模拟可控的异步下载与进度上报
      EmKit.instance.override(Ops.messageDownloadAttachment,
          (MessageDownloadAttachmentInput input) async {
        EmKit.instance.setAttachmentDownloadProgress(input.messageId, 55);
        final path = await downloadCompleter.future;
        return MessageDownloadAttachmentOutput(localPath: path);
      });

      final now = DateTime.now().millisecondsSinceEpoch;
      await tester.pumpWidget(
        MaterialApp(
          theme: EmTheme.lightTheme(),
          home: const EmChatPage(
            conversationId: 'peer_video',
            conversationType: ConversationType.single,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 注入发送方视频（65秒 -> 1:05，直接播放态）与接收方未下载视频（8秒 -> 0:08，待下载态）
      EmKit.instance.dataLayer.upsertMessages([
        Message(
          messageId: 'v_send',
          localId: 'v_send',
          conversationId: 'peer_video',
          conversationType: ConversationType.single,
          from: 'me',
          to: 'peer_video',
          type: MessageType.video,
          attachment: const Attachment(
            durationMs: 65000,
            fileName: 'out.mp4',
          ),
          timestamp: now,
          localTimestamp: now,
          status: MessageStatus.sent,
          direction: MessageDirection.send,
          ext: const {},
        ),
        Message(
          messageId: 'v_recv',
          localId: 'v_recv',
          conversationId: 'peer_video',
          conversationType: ConversationType.single,
          from: 'peer_video',
          to: 'me',
          type: MessageType.video,
          attachment: const Attachment(
            durationMs: 8000,
            fileName: 'in.mp4',
          ),
          timestamp: now + 1000,
          localTimestamp: now + 1000,
          status: MessageStatus.received,
          direction: MessageDirection.receive,
          ext: const {},
        ),
      ]);
      await tester.pumpAndSettle();

      // 1. 发送方显示播放按钮与 1:05 时长
      expect(find.byKey(const Key('em_video_play_v_send')), findsOneWidget);
      expect(find.text('1:05'), findsOneWidget);

      // 2. 接收方未下载显示下载按钮与 0:08 时长
      expect(find.byKey(const Key('em_video_download_v_recv')), findsOneWidget);
      expect(find.text('0:08'), findsOneWidget);

      // 3. 点击接收方视频触发下载，显示环形进度条与 55%
      await tester.tap(find.byKey(const Key('em_video_bubble_v_recv')));
      await tester.pump();
      expect(find.byKey(const Key('em_video_progress_v_recv')), findsOneWidget);
      expect(find.text('55%'), findsOneWidget);

      // 4. 下载完成写入真实本地路径，自动切换为播放态
      downloadCompleter.complete(downloadedFile.path);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('em_video_play_v_recv')), findsOneWidget);
      expect(find.byKey(const Key('em_video_progress_v_recv')), findsNothing);
    });

    testWidgets('文件卡片展示文件名、格式化大小、按后缀着色图标与下载进度条',
        (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final fileMsg = Message(
        messageId: 'f_pdf',
        localId: 'f_pdf',
        conversationId: 'peer_file',
        conversationType: ConversationType.single,
        from: 'peer_file',
        to: 'me',
        type: MessageType.file,
        attachment: const Attachment(
          fileName: '架构设计文档.pdf',
          sizeBytes: 2048 * 1024,
        ),
        timestamp: now,
        localTimestamp: now,
        status: MessageStatus.received,
        direction: MessageDirection.receive,
        ext: const {},
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: EmTheme.lightTheme(),
          home: Scaffold(
            body: Center(
              child: EmFileBubble(message: fileMsg, kit: EmKit.instance),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('架构设计文档.pdf'), findsOneWidget);
      expect(find.text('2.0 M · 点击下载'), findsOneWidget);
      // 校验 PDF 红色图标配色
      final (pdfColor, _) = EmFileBubble.resolveFileIconStyle('架构设计文档.pdf');
      expect(pdfColor, const Color(0xFFD64F4F));

      // 模拟下载中进度 40%，验证进度条与百分比文本出现
      EmKit.instance.setAttachmentDownloadProgress('f_pdf', 40);
      await tester.pump();
      expect(find.text('2.0 M · 下载中 40%'), findsOneWidget);
      expect(find.byKey(const Key('em_file_progress_f_pdf')), findsOneWidget);
    });

    testWidgets('纯净圆角图片气泡与弹性声波律动语音条渲染与交互正常',
        (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final imgMsg = Message(
        messageId: 'img_1',
        localId: 'img_1',
        conversationId: 'peer_media',
        conversationType: ConversationType.single,
        from: 'me',
        to: 'peer_media',
        type: MessageType.image,
        attachment: const Attachment(
          fileName: 'photo.jpg',
          width: 400,
          height: 300,
        ),
        timestamp: now,
        localTimestamp: now,
        status: MessageStatus.sent,
        direction: MessageDirection.send,
        ext: const {},
      );

      final voiceShort = Message(
        messageId: 'voice_3s',
        localId: 'voice_3s',
        conversationId: 'peer_media',
        conversationType: ConversationType.single,
        from: 'me',
        to: 'peer_media',
        type: MessageType.voice,
        attachment: const Attachment(durationMs: 3000),
        timestamp: now + 1000,
        localTimestamp: now + 1000,
        status: MessageStatus.sent,
        direction: MessageDirection.send,
        ext: const {},
      );

      expect(
        EmVoiceBubble.computeContentWidth(30),
        greaterThan(EmVoiceBubble.computeContentWidth(3)),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: EmTheme.lightTheme(),
          home: Scaffold(
            body: Column(
              children: [
                EmImageBubble(message: imgMsg),
                EmVoiceBubble(message: voiceShort),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('em_image_bubble_img_1')), findsOneWidget);
      expect(find.byKey(const Key('em_voice_bubble_voice_3s')), findsOneWidget);
      expect(find.byKey(const Key('em_voice_wave_voice_3s')), findsOneWidget);
      expect(find.text('3"'), findsOneWidget);

      // 点击语音条启动声波律动动画，推进时间后再次点击停止
      await tester.tap(find.byKey(const Key('em_voice_bubble_voice_3s')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const Key('em_voice_bubble_voice_3s')));
      await tester.pumpAndSettle();
    });
  });
}
