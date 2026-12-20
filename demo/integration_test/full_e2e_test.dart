import 'dart:io';

import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_demo/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// 真实测试资源根目录（宿主 macOS 路径，iOS 模拟器可直接读取）
const String _assetsDir = '/Users/dujiepeng/Desktop/assets';

/// 轮询 pump 直到条件满足或超时，避免网络请求动画导致 pumpAndSettle 超时
Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 30),
  Duration step = const Duration(milliseconds: 200),
  String? reason,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(step);
    if (condition()) return;
  }
  await tester.pump(step);
  expect(
    condition(),
    isTrue,
    reason: reason ?? '等待条件超时 (${timeout.inSeconds}s)',
  );
}

/// 辅助等待某个 Finder 出现，并等待路由转场动画稳定
Future<void> _waitForFinder(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 25),
  String? reason,
}) async {
  await _pumpUntil(
    tester,
    () => finder.evaluate().isNotEmpty,
    timeout: timeout,
    reason: reason ?? '未找到控件: $finder',
  );
  // 等待页面推入/弹窗动画完成，避免在转场过程中点击偏出屏幕
  await tester.pump(const Duration(milliseconds: 450));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Flutter 全量真实交互 + 7 类消息/附件真实发送端到端测试', (tester) async {
    // 校验 4 个真实附件文件在测试环境中可访问
    final imageFile = File('$_assetsDir/image.jpg');
    final voiceFile = File('$_assetsDir/voice.mp3');
    final videoFile = File('$_assetsDir/video.mp4');
    final docFile = File('$_assetsDir/README.md');
    expect(imageFile.existsSync(), isTrue, reason: '缺少测试图片: ${imageFile.path}');
    expect(voiceFile.existsSync(), isTrue, reason: '缺少测试语音: ${voiceFile.path}');
    expect(videoFile.existsSync(), isTrue, reason: '缺少测试视频: ${videoFile.path}');
    expect(docFile.existsSync(), isTrue, reason: '缺少测试文件: ${docFile.path}');
    debugPrint('[E2E] 真实附件校验通过: image=${imageFile.lengthSync()}B, voice=${voiceFile.lengthSync()}B, video=${videoFile.lengthSync()}B, doc=${docFile.lengthSync()}B');

    // 启动真实 Demo 应用（初始化真实 im_flutter_sdk 5.x + EmKit）
    await app.main();
    await _waitForFinder(tester, find.byKey(const Key('demo_brand_logo')));
    debugPrint('[E2E] 0. App 启动并渲染标准登录页 PASS');

    // 记录每条通过 Ops.messageSend 真实发送到环信服务端的消息回执
    final sentMessages = <Message>[];
    EmKit.instance.on(Ops.messageSend, (
      MessageSendInput input,
      MessageSendOutput output,
    ) {
      sentMessages.add(output.message);
      debugPrint(
        '[E2E] SDK 发送回执: type=${output.message.type.value}, '
        'msgId=${output.message.messageId}, status=${output.message.status.name}',
      );
    });

    // ==================== 1. 登录/注册分段切换 ====================
    await tester.tap(find.byKey(const Key('demo_tab_register')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('demo_confirm_password_field')), findsOneWidget);
    expect(find.byKey(const Key('demo_nickname_field')), findsOneWidget);
    expect(find.text('注册并登录'), findsOneWidget);

    await tester.tap(find.byKey(const Key('demo_tab_login')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('demo_confirm_password_field')), findsNothing);
    expect(find.byKey(const Key('demo_keep_login_checkbox')), findsOneWidget);
    debugPrint('[E2E] 1. 登录/注册分段切换 PASS');

    // ==================== 2. 密码显隐切换 ====================
    final pwdFieldFinder = find.byKey(const Key('demo_password_field'));
    expect(tester.widget<TextField>(pwdFieldFinder).obscureText, isTrue);
    await tester.tap(find.byKey(const Key('demo_password_visibility_btn')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(pwdFieldFinder).obscureText, isFalse);
    await tester.tap(find.byKey(const Key('demo_password_visibility_btn')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(pwdFieldFinder).obscureText, isTrue);
    debugPrint('[E2E] 2. 密码显隐切换 PASS');

    // ==================== 3. 真实登录 e2e_web_a ====================
    await tester.enterText(
      find.byKey(const Key('demo_user_field')),
      'e2e_web_a',
    );
    await tester.enterText(
      find.byKey(const Key('demo_password_field')),
      'Pass123456',
    );
    // 收起软键盘并确保登录按钮滚动至可见区后点击
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('demo_login_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('demo_login_btn')));
    await _waitForFinder(
      tester,
      find.byKey(const Key('em_kit_host_nav_bar')),
      timeout: const Duration(seconds: 30),
      reason: '登录 e2e_web_a 后未进入三 Tab 主界面',
    );
    expect(EmKit.instance.currentUserId, equals('e2e_web_a'));
    debugPrint('[E2E] 3. 真实登录 e2e_web_a（server-demo + 环信 5.x SDK）PASS');

    // ==================== 4. 点击底部三 Tab：消息 / 通讯录 / 我的 ====================
    final navBar = find.byKey(const Key('em_kit_host_nav_bar'));
    await tester.tap(find.descendant(of: navBar, matching: find.text('通讯录')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('em_contact_requests_entry')), findsOneWidget);
    expect(find.byKey(const Key('em_contact_groups_entry')), findsOneWidget);

    await tester.tap(find.descendant(of: navBar, matching: find.text('我的')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('demo_me_userid')), findsOneWidget);
    expect(find.text('ID: e2e_web_a'), findsOneWidget);

    await tester.tap(find.descendant(of: navBar, matching: find.text('消息')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('em_conv_add_menu')), findsOneWidget);
    debugPrint('[E2E] 4. 底部三 Tab（消息/通讯录/我的）切换 PASS');

    // ==================== 5. 通讯录真模糊搜索 e2e_web ====================
    await tester.tap(find.descendant(of: navBar, matching: find.text('通讯录')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('em_contact_add_btn')));
    await _waitForFinder(
      tester,
      find.byKey(const Key('em_add_contact_search_field')),
    );
    await tester.enterText(
      find.byKey(const Key('em_add_contact_search_field')),
      'e2e_web',
    );
    await tester.tap(find.byKey(const Key('em_add_contact_search_btn')));
    await _waitForFinder(
      tester,
      find.byKey(const Key('em_search_user_e2e_web_b')),
      timeout: const Duration(seconds: 15),
      reason: '真模糊搜索 e2e_web 未返回 e2e_web_b',
    );
    // server-demo /api/users/search 排除当前登录用户自身，校验匹配到 e2e_web_b
    expect(find.byKey(const Key('em_search_user_e2e_web_b')), findsOneWidget);
    debugPrint('[E2E] 5. 通讯录真模糊搜索 e2e_web PASS');

    // ==================== 6. 进入与 e2e_web_b 的单聊 ====================
    await tester.tap(find.byKey(const Key('em_search_user_e2e_web_b')));
    await _waitForFinder(tester, find.byKey(const Key('em_profile_send_msg')));
    await tester.tap(find.byKey(const Key('em_profile_send_msg')));
    await _waitForFinder(tester, find.byKey(const Key('em_chat_input')));
    debugPrint('[E2E] 6. 进入与 e2e_web_b 的单聊页面 PASS');

    // 确保名片选择页至少有一位候选联系人（若服务端好友表为空则补入 e2e_web_b）
    if (EmKit.instance.dataLayer.contacts.isEmpty) {
      EmKit.instance.dataLayer.upsertContact(
        const User(userId: 'e2e_web_b', nickname: 'e2e_web_b'),
      );
    }

    // ==================== 7. 展开 4×2 加号面板并验证所有入口 ====================
    Future<void> openPlusPanel() async {
      await tester.tap(find.byKey(const Key('em_chat_plus_btn')));
      await _waitForFinder(tester, find.byKey(const Key('em_composer_plus_grid')));
      await tester.pump(const Duration(milliseconds: 200));
    }

    await openPlusPanel();
    expect(find.byKey(const Key('em_plus_action_image')), findsOneWidget);
    expect(find.byKey(const Key('em_plus_action_camera')), findsOneWidget);
    expect(find.byKey(const Key('em_plus_action_video')), findsOneWidget);
    expect(find.byKey(const Key('em_plus_action_file')), findsOneWidget);
    expect(find.byKey(const Key('em_plus_action_location')), findsOneWidget);
    expect(find.byKey(const Key('em_plus_action_card')), findsOneWidget);
    expect(find.byKey(const Key('em_plus_action_quickReply')), findsOneWidget);
    expect(find.byKey(const Key('em_plus_action_callAudio')), findsOneWidget);
    debugPrint('[E2E] 7. 展开 4×2 加号面板（8 宫格首页入口完整可见）PASS');

    // 7.1 点击「快捷回复」触发下期见提示
    await tester.tap(find.byKey(const Key('em_plus_action_quickReply')));
    await _waitForFinder(tester, find.text('「quickReply」下期见'));
    app.appMessengerKey.currentState?.removeCurrentSnackBar();
    await tester.pumpAndSettle();
    debugPrint('[E2E] 7.1 点击「快捷回复」下期见提示 PASS');

    // 7.2 注入真实附件选择器（通过标准 Op override 机制，使用 /Users/dujiepeng/Desktop/assets/ 真实文件）
    EmKit.instance.override(Ops.mediaPickImage, (MediaPickImageInput _) async {
      return MediaPickImageOutput(
        files: [
          MediaFile(
            localPath: imageFile.path,
            fileName: 'image.jpg',
            mimeType: 'image/jpeg',
            sizeBytes: imageFile.lengthSync(),
          ),
        ],
      );
    });
    EmKit.instance.override(Ops.mediaCapture, (MediaCaptureInput _) async {
      return MediaCaptureOutput(
        file: MediaFile(
          localPath: imageFile.path,
          fileName: 'capture_image.jpg',
          mimeType: 'image/jpeg',
          sizeBytes: imageFile.lengthSync(),
        ),
      );
    });
    EmKit.instance.override(Ops.mediaPickVideo, (void _) async {
      return MediaPickVideoOutput(
        file: MediaFile(
          localPath: videoFile.path,
          fileName: 'video.mp4',
          mimeType: 'video/mp4',
          sizeBytes: videoFile.lengthSync(),
          durationMs: 5000,
        ),
      );
    });
    EmKit.instance.override(Ops.filePick, (void _) async {
      return FilePickOutput(
        file: MediaFile(
          localPath: docFile.path,
          fileName: 'README.md',
          mimeType: 'text/markdown',
          sizeBytes: docFile.lengthSync(),
        ),
      );
    });
    EmKit.instance.override(Ops.voiceRecord, (VoiceRecordInput _) async {
      return VoiceRecordOutput(
        file: MediaFile(
          localPath: voiceFile.path,
          fileName: 'voice.mp3',
          mimeType: 'audio/mpeg',
          sizeBytes: voiceFile.lengthSync(),
          durationMs: 3000,
        ),
      );
    });

    // 辅助函数：等待新增一条指定类型且发送成功的真实服务端消息
    Future<Message> waitSentMessage(MessageType expectedType, int prevCount) async {
      await _pumpUntil(
        tester,
        () => sentMessages.length > prevCount,
        timeout: const Duration(seconds: 45),
        reason: '等待 ${expectedType.value} 消息上传与服务端确认超时',
      );
      final latest = sentMessages.last;
      expect(latest.type, equals(expectedType));
      expect(
        latest.status,
        equals(MessageStatus.sent),
        reason: '${expectedType.value} 消息未达到 sent 状态: ${latest.status}',
      );
      expect(
        latest.messageId.startsWith('local-'),
        isFalse,
        reason: '${expectedType.value} 消息未获得服务端 msgId: ${latest.messageId}',
      );
      return latest;
    }

    // 7.3 点击「相册」真实上传发送 image.jpg
    var prevCount = sentMessages.length;
    await openPlusPanel();
    await tester.tap(find.byKey(const Key('em_plus_action_image')));
    final imgMsg = await waitSentMessage(MessageType.image, prevCount);
    debugPrint('[E2E] 7.2 相册真实上传发送 image.jpg PASS (msgId=${imgMsg.messageId})');

    // 7.4 点击「拍摄」真实上传发送 image.jpg
    prevCount = sentMessages.length;
    await openPlusPanel();
    await tester.tap(find.byKey(const Key('em_plus_action_camera')));
    final captureMsg = await waitSentMessage(MessageType.image, prevCount);
    debugPrint('[E2E] 7.3 拍摄真实上传发送 image.jpg PASS (msgId=${captureMsg.messageId})');

    // 7.5 点击「视频」真实上传发送 video.mp4
    prevCount = sentMessages.length;
    await openPlusPanel();
    await tester.tap(find.byKey(const Key('em_plus_action_video')));
    final videoMsg = await waitSentMessage(MessageType.video, prevCount);
    debugPrint('[E2E] 7.4 视频真实上传发送 video.mp4 PASS (msgId=${videoMsg.messageId})');

    // 7.6 点击「文件」真实上传发送 README.md
    prevCount = sentMessages.length;
    await openPlusPanel();
    await tester.tap(find.byKey(const Key('em_plus_action_file')));
    final fileMsg = await waitSentMessage(MessageType.file, prevCount);
    debugPrint('[E2E] 7.5 文件真实上传发送 README.md PASS (msgId=${fileMsg.messageId})');

    // 7.7 点击「位置」进入示例位置页并点击发送
    prevCount = sentMessages.length;
    await openPlusPanel();
    await tester.tap(find.byKey(const Key('em_plus_action_location')));
    await _waitForFinder(tester, find.byKey(const Key('em_location_send_btn')));
    await tester.tap(find.byKey(const Key('em_location_send_btn')));
    final locMsg = await waitSentMessage(MessageType.location, prevCount);
    debugPrint('[E2E] 7.6 位置真实发送 PASS (msgId=${locMsg.messageId})');

    // 7.8 点击「名片」选择联系人并确认发送
    prevCount = sentMessages.length;
    await openPlusPanel();
    await tester.tap(find.byKey(const Key('em_plus_action_card')));
    await _waitForFinder(tester, find.text('选择联系人'));
    await tester.tap(find.byType(ListTile).first);
    await _waitForFinder(tester, find.text('发送名片'));
    await tester.tap(find.text('发送'));
    final cardMsg = await waitSentMessage(MessageType.userCard, prevCount);
    debugPrint('[E2E] 7.7 名片真实发送 PASS (msgId=${cardMsg.messageId})');

    // 7.9 切换语音模式并长按「按住 说话」真实上传发送 voice.mp3
    prevCount = sentMessages.length;
    await tester.tap(find.byKey(const Key('em_chat_voice_toggle_btn')));
    await _waitForFinder(tester, find.byKey(const Key('em_chat_voice_hold_bar')));
    final voiceBarCenter = tester.getCenter(
      find.byKey(const Key('em_chat_voice_hold_bar')),
    );
    final gesture = await tester.startGesture(voiceBarCenter);
    await tester.pump(const Duration(milliseconds: 650));
    await gesture.up();
    final voiceMsg = await waitSentMessage(MessageType.voice, prevCount);
    // 切回文本输入模式
    await tester.tap(find.byKey(const Key('em_chat_voice_toggle_btn')));
    await _waitForFinder(tester, find.byKey(const Key('em_chat_input')));
    debugPrint('[E2E] 7.8 语音真实上传发送 voice.mp3 PASS (msgId=${voiceMsg.messageId})');

    // 7.10 输入并真实发送文本消息
    final textBody = 'Flutter全量E2E文本-${DateTime.now().millisecondsSinceEpoch}';
    prevCount = sentMessages.length;
    await tester.enterText(find.byKey(const Key('em_chat_input')), textBody);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('em_chat_send_btn')));
    final textMsg = await waitSentMessage(MessageType.text, prevCount);
    debugPrint('[E2E] 7.9 文本真实发送 PASS (msgId=${textMsg.messageId})');

    // ==================== 8. 长按消息菜单 ====================
    await _waitForFinder(tester, find.text(textBody));
    await tester.longPress(find.text(textBody));
    await _waitForFinder(tester, find.byKey(const Key('em_msg_action_copy')));
    expect(find.byKey(const Key('em_msg_action_recall')), findsOneWidget);
    expect(find.byKey(const Key('em_msg_action_delete')), findsOneWidget);
    expect(find.byKey(const Key('em_msg_action_translate')), findsOneWidget);
    await tester.tap(find.byKey(const Key('em_msg_action_copy')));
    await _waitForFinder(tester, find.text('已复制到剪贴板'));
    app.appMessengerKey.currentState?.removeCurrentSnackBar();
    await tester.pumpAndSettle();
    debugPrint('[E2E] 8. 长按消息菜单与复制动作 PASS');

    // 退回主页面（EmKitHost）
    app.appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
    await _waitForFinder(tester, find.byKey(const Key('em_kit_host_nav_bar')));

    // ==================== 9. 建群 -> 群发消息 -> 解散群聊 ====================
    await tester.tap(find.descendant(of: navBar, matching: find.text('消息')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('em_conv_add_menu')));
    await _waitForFinder(tester, find.text('发起群聊'));
    await tester.tap(find.text('发起群聊'));
    await _waitForFinder(
      tester,
      find.byKey(const Key('em_create_group_name_field')),
    );

    final groupName = 'FlutterE2E群${DateTime.now().millisecondsSinceEpoch % 10000}';
    await tester.enterText(
      find.byKey(const Key('em_create_group_name_field')),
      groupName,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('em_create_group_submit_btn')));
    await _waitForFinder(
      tester,
      find.byKey(const Key('em_chat_input')),
      timeout: const Duration(seconds: 25),
      reason: '创建群聊后未进入群聊页',
    );
    debugPrint('[E2E] 9.1 建群成功并进入群聊页 ($groupName) PASS');

    // 群发一条真实文本消息
    final groupMsgText = '群消息E2E-${DateTime.now().millisecondsSinceEpoch}';
    prevCount = sentMessages.length;
    await tester.enterText(find.byKey(const Key('em_chat_input')), groupMsgText);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('em_chat_send_btn')));
    final groupSentMsg = await waitSentMessage(MessageType.text, prevCount);
    expect(groupSentMsg.conversationType, equals(ConversationType.group));
    debugPrint('[E2E] 9.2 群发真实消息 PASS (msgId=${groupSentMsg.messageId})');

    // 进入群详情 -> 解散群聊
    await tester.tap(find.byKey(const Key('em_chat_info_btn')));
    await _waitForFinder(
      tester,
      find.byKey(const Key('em_group_destroy_btn')),
      timeout: const Duration(seconds: 20),
      reason: '群详情页未出现解散群聊按钮',
    );
    await tester.tap(find.byKey(const Key('em_group_destroy_btn')));
    await _waitForFinder(tester, find.text('解散'));
    await tester.tap(find.text('解散'));
    await _waitForFinder(
      tester,
      find.byKey(const Key('em_kit_host_nav_bar')),
      timeout: const Duration(seconds: 20),
      reason: '解散群聊后未回到首页',
    );
    debugPrint('[E2E] 9.3 解散群聊并回到首页 PASS');

    // ==================== 10. 我的页改签名与退出登录弹窗 ====================
    await tester.tap(find.descendant(of: navBar, matching: find.text('我的')));
    await tester.pumpAndSettle();
    await _waitForFinder(
      tester,
      find.byKey(const Key('demo_edit_signature_tile')),
    );
    await tester.tap(find.byKey(const Key('demo_edit_signature_tile')));
    await _waitForFinder(
      tester,
      find.byKey(const Key('demo_edit_signature_field')),
    );
    final newSig = 'Flutter真实E2E签名-${DateTime.now().millisecondsSinceEpoch % 10000}';
    await tester.enterText(
      find.byKey(const Key('demo_edit_signature_field')),
      newSig,
    );
    await tester.tap(find.byKey(const Key('demo_edit_profile_save_btn')));
    await _waitForFinder(
      tester,
      find.text(newSig),
      timeout: const Duration(seconds: 15),
      reason: '修改个人签名后界面未展示新签名',
    );
    debugPrint('[E2E] 10.1 我的页修改个人签名（PATCH /api/me）PASS');

    // 点击退出登录，验证二次确认弹窗并确认退出
    await tester.tap(find.byKey(const Key('demo_logout_btn')));
    await _waitForFinder(tester, find.textContaining('确定要退出当前账号'));
    // 弹窗内确认按钮文案为「退出登录」（最后一个匹配项为弹窗按钮）
    await tester.tap(find.text('退出登录').last);
    await _waitForFinder(
      tester,
      find.byKey(const Key('demo_brand_logo')),
      timeout: const Duration(seconds: 20),
      reason: '确认退出登录后未返回登录页',
    );
    debugPrint('[E2E] 10.2 退出登录二次确认弹窗与登出返回登录页 PASS');
    debugPrint('[E2E] === 全量真实交互与 7 类消息/附件 E2E 测试全部通过 ===');
  });
}
