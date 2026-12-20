// emkit 一期全量真实 SDK E2E 集成测试（im_flutter_sdk 5.1.0 + EmKit）
// 运行命令（iOS 模拟器）：
//   flutter test integration_test/e2e_test.dart -d 97F396F3-C313-457F-99DF-055697500530
//
// 测试用户: emkit_flutter_a
// 对端用户: emkit_bot（由 peer-bot 驱动）
// 本地服务: server-demo (3000) / peer-bot (3918)

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:emkit/emkit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:im_flutter_sdk/im_flutter_sdk.dart' as em;
import 'package:integration_test/integration_test.dart';

// ---- 环境配置（iOS 模拟器直连 127.0.0.1，Android 模拟器走 10.0.2.2）----
String get _host => Platform.isAndroid ? '10.0.2.2' : '127.0.0.1';
String get _serverDemo => 'http://$_host:3000';
String get _peerBot => 'http://$_host:3918';

const _deviceUser = 'emkit_flutter_a';
const _botUser = 'emkit_bot';
const _password = 'emkit-e2e-pass';

/// 生成纯字母随机标签（避免触发测试环境内容审核数字规则 MODERATION_001）
String _alphaTag([int length = 8]) {
  final rnd = Random();
  return List.generate(length, (_) => String.fromCharCode(97 + rnd.nextInt(26)))
      .join();
}

// ---- HTTP 工具函数 ----

Future<Map<String, dynamic>> _post(String url, Map<String, dynamic> body) async {
  final client = HttpClient();
  try {
    final req = await client.postUrl(Uri.parse(url));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body));
    final res = await req.close();
    final raw = await res.transform(utf8.decoder).join();
    return jsonDecode(raw) as Map<String, dynamic>;
  } finally {
    client.close();
  }
}

Future<Map<String, dynamic>> _get(String url) async {
  final client = HttpClient();
  try {
    final req = await client.getUrl(Uri.parse(url));
    final res = await req.close();
    final raw = await res.transform(utf8.decoder).join();
    return jsonDecode(raw) as Map<String, dynamic>;
  } finally {
    client.close();
  }
}

Future<String> _fetchToken(String userId) async {
  final resp = await _post(
    '$_serverDemo/api/login',
    {'username': userId, 'password': _password},
  );
  return resp['token'] as String;
}

Future<String> _botSend(String text, {Map<String, dynamic>? ext}) async {
  final body = <String, dynamic>{'to': _deviceUser, 'text': text};
  if (ext != null) body['ext'] = ext;
  final result = await _post('$_peerBot/send', body);
  if (result.containsKey('error')) {
    throw TestFailure('bot send failed for "$text": ${result['error']}');
  }
  return result['serverId'] as String? ?? '';
}

Future<List<Map<String, dynamic>>> _botInbox({int since = 0}) async {
  final result = await _get('$_peerBot/inbox?from=$_deviceUser&since=$since');
  final msgs = result['messages'] as List;
  return msgs.cast<Map<String, dynamic>>();
}

/// 构造待发送的 catalog Message
Message _buildMsg({
  required String to,
  required ConversationType convType,
  required MessageType type,
  String? text,
  Attachment? attachment,
  Location? location,
  UserCard? card,
  Map<String, String> ext = const {},
}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  return Message(
    messageId: 'local-$now-${Random().nextInt(9999)}',
    localId: 'local-$now-${Random().nextInt(9999)}',
    conversationId: to,
    conversationType: convType,
    from: _deviceUser,
    to: to,
    type: type,
    text: text,
    attachment: attachment,
    location: location,
    card: card,
    timestamp: now,
    localTimestamp: now,
    status: MessageStatus.sending,
    direction: MessageDirection.send,
    ext: ext,
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late String appKey;

  setUpAll(() async {
    // 1. 确保设备用户在 server-demo 与环信后端均已存在
    await _post(
      '$_serverDemo/api/register',
      {'username': _deviceUser, 'password': _password},
    );
    await _post('$_peerBot/users/ensure', {
      'users': [_deviceUser],
    });

    // 2. 从 server-demo 获取 AppKey（不写死）
    final resp = await _post(
      '$_serverDemo/api/login',
      {'username': _deviceUser, 'password': _password},
    );
    appKey = resp['appKey'] as String;

    // 3. 宿主初始化环信 5.x SDK
    await em.ChatClient.getInstance.init(em.ChatOptions.withAppKey(appKey));
    await em.ChatClient.getInstance.startCallback();

    // 4. 通过 EmKit.setup 接入已初始化的 SDK
    EmKit.instance.setup(
      em.ChatClient.getInstance,
      EmKitConfig(tokenProvider: _fetchToken),
    );
  });

  group('emkit 一期全量 E2E — Flutter im_flutter_sdk 5.1.0', () {
    // ---- E1 登录 & connection.changed ----
    testWidgets('E1 登录与连接状态变更', (tester) async {
      final kit = EmKit.instance;
      final connected = Completer<void>();
      final cancel = kit.events.on(EventNames.connectionChanged, (e) {
        final payload = e.payload as ConnectionChangedPayload;
        if (payload.state == ConnectionState.connected && !connected.isCompleted) {
          connected.complete();
        }
      });

      await kit.login(_deviceUser);
      await connected.future.timeout(const Duration(seconds: 15));
      cancel();

      expect(kit.currentUserId, _deviceUser);
    });

    // ---- E2 离线消息与会话列表 ----
    testWidgets('E2 离线消息与会话列表未读计数', (tester) async {
      final kit = EmKit.instance;
      await kit.logout();
      await Future.delayed(const Duration(seconds: 1));

      final tag = _alphaTag();
      await _botSend('offline alpha $tag');
      await _botSend('offline bravo $tag');
      final lastText = 'offline charlie $tag';
      await _botSend(lastText);

      await Future.delayed(const Duration(seconds: 1));

      final connected = Completer<void>();
      final cancel = kit.events.on(EventNames.connectionChanged, (e) {
        final p = e.payload as ConnectionChangedPayload;
        if (p.state == ConnectionState.connected && !connected.isCompleted) {
          connected.complete();
        }
      });

      await kit.login(_deviceUser);
      await connected.future.timeout(const Duration(seconds: 15));
      cancel();

      // 轮询等待离线消息同步落库（最多 15 秒）
      Conversation? botConv;
      for (int i = 0; i < 15; i++) {
        final out = await kit.run(
          Ops.conversationLoadList,
          const ConversationLoadListInput(),
        );
        final matched =
            out.items.where((c) => c.conversationId == _botUser).toList();
        if (matched.isNotEmpty &&
            matched.first.unreadCount >= 3 &&
            matched.first.lastMessage?.text == lastText) {
          botConv = matched.first;
          break;
        }
        await Future.delayed(const Duration(seconds: 1));
      }

      expect(botConv, isNotNull, reason: '应收到 3 条以上离线消息并出现在会话列表中');
      expect(botConv!.unreadCount, greaterThanOrEqualTo(3));
      expect(botConv.lastMessage?.text, lastText);
    });

    // ---- E3 打开会话、历史消息顺序与标已读 ----
    testWidgets('E3 历史消息升序加载与 conversation.markRead', (tester) async {
      final kit = EmKit.instance;
      kit.dataLayer.activateMessageWindow(_botUser, ConversationType.single);

      final history = await kit.run(
        Ops.messageLoadHistory,
        const MessageLoadHistoryInput(
          conversationId: _botUser,
          type: ConversationType.single,
          limit: 20,
        ),
      );
      expect(history.items.length, greaterThanOrEqualTo(3));
      for (int i = 1; i < history.items.length; i++) {
        expect(
          history.items[i].timestamp,
          greaterThanOrEqualTo(history.items[i - 1].timestamp),
        );
      }

      await kit.run(
        Ops.conversationMarkRead,
        const ConversationMarkReadInput(
          conversationId: _botUser,
          type: ConversationType.single,
        ),
      );

      final listOut = await kit.run(
        Ops.conversationLoadList,
        const ConversationLoadListInput(),
      );
      final botConv =
          listOut.items.firstWhere((c) => c.conversationId == _botUser);
      expect(botConv.unreadCount, 0);
    });

    // ---- E4 发送文本消息：localId -> serverId，不重复，bot 收到 ----
    testWidgets('E4 通过 Ops.messageSend 发送文本消息并校验对端收件箱', (tester) async {
      final kit = EmKit.instance;
      kit.dataLayer.activateMessageWindow(_botUser, ConversationType.single);

      final sendTs = DateTime.now().millisecondsSinceEpoch;
      final tag = _alphaTag();
      final text = 'hello from flutter phase one $tag';

      final msg = _buildMsg(
        to: _botUser,
        convType: ConversationType.single,
        type: MessageType.text,
        text: text,
        ext: {'runTag': tag},
      );

      final out = await kit.run(Ops.messageSend, MessageSendInput(message: msg));
      expect(out.message.status, MessageStatus.sent);
      expect(out.message.messageId, isNot(equals(out.message.localId)));

      // 验证数据层窗口唯一出现一次
      final inWindow = kit.dataLayer.messages
          .where((m) => m.text == text && m.ext['runTag'] == tag)
          .toList();
      expect(inWindow.length, 1);

      // 验证 peer-bot 收件箱收到该消息
      await Future.delayed(const Duration(seconds: 2));
      final inbox = await _botInbox(since: sendTs);
      final received = inbox
          .where(
            (m) => m['text'] == text && (m['ext'] as Map?)?['runTag'] == tag,
          )
          .toList();
      expect(received.length, greaterThanOrEqualTo(1));
    });

    // ---- E5 在线接收 ----
    testWidgets('E5 在线接收消息并幂等写入数据层', (tester) async {
      final kit = EmKit.instance;
      kit.dataLayer.activateMessageWindow(_botUser, ConversationType.single);

      final tag = _alphaTag();
      final msgText = 'emkit online receive $tag';
      final receivedCompleter = Completer<Message>();
      final sub = kit.dataLayer.messageStream.listen((msgs) {
        for (final m in msgs) {
          if (m.text == msgText && !receivedCompleter.isCompleted) {
            receivedCompleter.complete(m);
          }
        }
      });

      await _botSend(msgText);
      await receivedCompleter.future.timeout(const Duration(seconds: 20));
      await sub.cancel();

      final matched =
          kit.dataLayer.messages.where((m) => m.text == msgText).toList();
      expect(matched.length, 1);
    });

    // ---- E6 拦截 message.send 写回 ext ----
    testWidgets('E6 intercept(Ops.messageSend) 写入 ext.emkitTrace', (tester) async {
      final kit = EmKit.instance;
      final traceTag = _alphaTag(10);
      final sendTs = DateTime.now().millisecondsSinceEpoch;
      final text = 'intercepted text $traceTag';

      kit.intercept(Ops.messageSend, (input, next) async {
        final m = input.message;
        final updated = Message(
          messageId: m.messageId,
          localId: m.localId,
          conversationId: m.conversationId,
          conversationType: m.conversationType,
          from: m.from,
          to: m.to,
          type: m.type,
          text: m.text,
          attachment: m.attachment,
          location: m.location,
          card: m.card,
          timestamp: m.timestamp,
          localTimestamp: m.localTimestamp,
          status: m.status,
          direction: m.direction,
          ext: {...m.ext, 'emkitTrace': traceTag},
        );
        return next(MessageSendInput(message: updated));
      });

      final out = await kit.run(
        Ops.messageSend,
        MessageSendInput(
          message: _buildMsg(
            to: _botUser,
            convType: ConversationType.single,
            type: MessageType.text,
            text: text,
          ),
        ),
      );

      expect(out.message.ext['emkitTrace'], traceTag);

      await Future.delayed(const Duration(seconds: 2));
      final inbox = await _botInbox(since: sendTs);
      final hit = inbox
          .where(
            (m) =>
                m['text'] == text &&
                (m['ext'] as Map?)?['emkitTrace'] == traceTag,
          )
          .toList();
      expect(hit.length, greaterThanOrEqualTo(1));
    });

    // ---- E7 重连对账 ----
    testWidgets('E7 断线重连对账不丢不重', (tester) async {
      final kit = EmKit.instance;
      await kit.logout();
      await Future.delayed(const Duration(seconds: 1));

      final msg1 = 'reconcile alpha ${_alphaTag()}';
      final msg2 = 'reconcile bravo ${_alphaTag()}';
      await _botSend(msg1);
      await _botSend(msg2);
      await Future.delayed(const Duration(seconds: 1));

      final connected = Completer<void>();
      final cancel = kit.events.on(EventNames.connectionChanged, (e) {
        final p = e.payload as ConnectionChangedPayload;
        if (p.state == ConnectionState.connected && !connected.isCompleted) {
          connected.complete();
        }
      });

      await kit.login(_deviceUser);
      await connected.future.timeout(const Duration(seconds: 15));
      cancel();

      kit.dataLayer.activateMessageWindow(_botUser, ConversationType.single);
      List<Message> loaded = const [];
      for (int i = 0; i < 15; i++) {
        final h = await kit.run(
          Ops.messageLoadHistory,
          const MessageLoadHistoryInput(
            conversationId: _botUser,
            type: ConversationType.single,
            limit: 50,
          ),
        );
        loaded = h.items;
        if (loaded.any((m) => m.text == msg1) &&
            loaded.any((m) => m.text == msg2)) {
          break;
        }
        await Future.delayed(const Duration(seconds: 1));
      }

      expect(loaded.where((m) => m.text == msg1).length, 1);
      expect(loaded.where((m) => m.text == msg2).length, 1);
    });

    // ---- E8 发送真实图片消息 ----
    testWidgets('E8 发送真实图片附件消息', (tester) async {
      final kit = EmKit.instance;
      // 将打包的 assets/image.jpg 写入模拟器临时目录
      final byteData = await rootBundle.load('assets/image.jpg');
      final imgFile = File('${Directory.systemTemp.path}/e2e_image.jpg');
      await imgFile.writeAsBytes(
        byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        ),
      );
      expect(imgFile.existsSync(), isTrue);

      final imgMsg = _buildMsg(
        to: _botUser,
        convType: ConversationType.single,
        type: MessageType.image,
        attachment: Attachment(
          localPath: imgFile.path,
          fileName: 'e2e_image.jpg',
          sizeBytes: imgFile.lengthSync(),
        ),
      );

      final out = await kit.run(Ops.messageSend, MessageSendInput(message: imgMsg));
      expect(out.message.type, MessageType.image);
      expect(out.message.status, MessageStatus.sent);
      expect(out.message.messageId, isNot(equals(out.message.localId)));
      expect(out.message.attachment?.remoteUrl, isNotEmpty);
    });

    // ---- E9 发送真实位置消息 ----
    testWidgets('E9 发送真实位置消息（GCJ-02）', (tester) async {
      final kit = EmKit.instance;
      final locMsg = _buildMsg(
        to: _botUser,
        convType: ConversationType.single,
        type: MessageType.location,
        location: const Location(
          latitude: 39.908823,
          longitude: 116.397470,
          name: 'Easemob HQ',
          address: 'Beijing Haidian',
        ),
      );

      final out = await kit.run(Ops.messageSend, MessageSendInput(message: locMsg));
      expect(out.message.type, MessageType.location);
      expect(out.message.status, MessageStatus.sent);
      expect(out.message.location?.latitude, closeTo(39.908823, 0.001));
      expect(out.message.ext['coordType'], 'gcj02');
    });

    // ---- E10 发送真实名片消息 ----
    testWidgets('E10 发送真实名片消息（userCard）', (tester) async {
      final kit = EmKit.instance;
      final cardMsg = _buildMsg(
        to: _botUser,
        convType: ConversationType.single,
        type: MessageType.userCard,
        card: const UserCard(
          userId: _deviceUser,
          nickname: 'Flutter Tester',
        ),
      );

      final out = await kit.run(Ops.messageSend, MessageSendInput(message: cardMsg));
      expect(out.message.type, MessageType.userCard);
      expect(out.message.status, MessageStatus.sent);
      expect(out.message.card?.userId, _deviceUser);
      expect(out.message.card?.nickname, 'Flutter Tester');
    });

    // ---- E11 消息撤回与消息删除 ----
    testWidgets('E11 消息撤回（message.recall）与删除（message.delete）', (tester) async {
      final kit = EmKit.instance;
      kit.dataLayer.activateMessageWindow(_botUser, ConversationType.single);

      // 1. 发送一条消息并立即撤回
      final recallTarget = await kit.run(
        Ops.messageSend,
        MessageSendInput(
          message: _buildMsg(
            to: _botUser,
            convType: ConversationType.single,
            type: MessageType.text,
            text: 'message to recall ${_alphaTag()}',
          ),
        ),
      );
      await kit.run(
        Ops.messageRecall,
        MessageRecallInput(messageId: recallTarget.message.messageId),
      );
      expect(
        kit.dataLayer.findMessage(recallTarget.message.messageId),
        isNull,
      );

      // 2. 发送一条消息并删除
      final deleteTarget = await kit.run(
        Ops.messageSend,
        MessageSendInput(
          message: _buildMsg(
            to: _botUser,
            convType: ConversationType.single,
            type: MessageType.text,
            text: 'message to delete ${_alphaTag()}',
          ),
        ),
      );
      await kit.run(
        Ops.messageDelete,
        MessageDeleteInput(messageId: deleteTarget.message.messageId),
      );
      expect(
        kit.dataLayer.findMessage(deleteTarget.message.messageId),
        isNull,
      );
    });

    // ---- E12 会话置顶与取消置顶 ----
    testWidgets('E12 会话置顶与取消置顶（conversation.setPinned）', (tester) async {
      final kit = EmKit.instance;

      await kit.run(
        Ops.conversationSetPinned,
        const ConversationSetPinnedInput(
          conversationId: _botUser,
          type: ConversationType.single,
          pinned: true,
        ),
      );
      final pinnedList = await kit.run(
        Ops.conversationLoadList,
        const ConversationLoadListInput(),
      );
      final pinnedConv =
          pinnedList.items.firstWhere((c) => c.conversationId == _botUser);
      expect(pinnedConv.isPinned, isTrue);

      await kit.run(
        Ops.conversationSetPinned,
        const ConversationSetPinnedInput(
          conversationId: _botUser,
          type: ConversationType.single,
          pinned: false,
        ),
      );
      final unpinnedList = await kit.run(
        Ops.conversationLoadList,
        const ConversationLoadListInput(),
      );
      final unpinnedConv =
          unpinnedList.items.firstWhere((c) => c.conversationId == _botUser);
      expect(unpinnedConv.isPinned, isFalse);
    });

    // ---- E13 好友申请与联系人列表 ----
    testWidgets('E13 发起好友申请与拉取联系人列表', (tester) async {
      final kit = EmKit.instance;
      await kit.run(
        Ops.contactSendRequest,
        const ContactSendRequestInput(
          userId: _botUser,
          reason: 'hello friend from flutter',
        ),
      );

      final contactsOut = await kit.run<void, ContactLoadListOutput>(
        Ops.contactLoadList,
        null,
      );
      expect(contactsOut.items, isA<List<User>>());
    });

    // ---- E14 建群、拉群信息/成员、发群消息与解散清理 ----
    testWidgets('E14 建群、查群成员、发送群消息与解散群聊', (tester) async {
      final kit = EmKit.instance;
      final groupName = 'Flutter E2E ${_alphaTag(5)}';

      // 1. 建群并邀请 emkit_bot
      final created = await kit.run(
        Ops.groupCreate,
        GroupCreateInput(
          name: groupName,
          description: 'phase one flutter test group',
          memberIds: const [_botUser],
          allowMemberInvite: true,
        ),
      );
      final groupId = created.groupId;
      expect(groupId, isNotEmpty);

      try {
        // 2. 获取群详情与群成员
        final infoOut = await kit.run(
          Ops.groupFetchInfo,
          GroupFetchInfoInput(groupId: groupId),
        );
        expect(infoOut.group.groupId, groupId);
        expect(infoOut.group.name, groupName);

        final membersOut = await kit.run(
          Ops.groupLoadMembers,
          GroupLoadMembersInput(groupId: groupId),
        );
        expect(membersOut.items.any((m) => m.userId == _deviceUser), isTrue);

        // 3. 发送群文本消息
        kit.dataLayer.activateMessageWindow(groupId, ConversationType.group);
        final groupText = 'hello group from flutter ${_alphaTag()}';
        final sent = await kit.run(
          Ops.messageSend,
          MessageSendInput(
            message: _buildMsg(
              to: groupId,
              convType: ConversationType.group,
              type: MessageType.text,
              text: groupText,
            ),
          ),
        );
        expect(sent.message.status, MessageStatus.sent);
        expect(sent.message.conversationType, ConversationType.group);
        expect(sent.message.conversationId, groupId);
      } finally {
        // 4. 解散测试群，保持测试环境干净
        await kit.run(Ops.groupDestroy, GroupDestroyInput(groupId: groupId));
        await kit.logout();
      }
    });
  });
}
