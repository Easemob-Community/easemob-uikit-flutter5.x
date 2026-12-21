import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    EmKit.instance.reset();
  });

  tearDown(() {
    EmKit.instance.reset();
  });

  testWidgets('进入聊天页自动批量补齐缺失 senderId 资料并实时刷新头像与昵称', (tester) async {
    // 记录 userProvider 被请求的用户 ID 列表
    final requestedIds = <String>[];
    EmKit.instance.setup(
      null,
      EmKitConfig(
        userProvider: (ids) async {
          requestedIds.addAll(ids);
          return ids
              .map(
                (id) => User(
                  userId: id,
                  nickname: id == 'peer_1' ? '林知夏' : '我自己',
                  avatarUrl: 'https://example.com/avatar/$id.png',
                ),
              )
              .toList();
        },
      ),
    );

    // 预置群聊消息（分别来自 peer_1 与 self_1）
    const peerMsg = Message(
      messageId: 'm_peer',
      localId: 'm_peer',
      conversationId: 'g_100',
      conversationType: ConversationType.group,
      from: 'peer_1',
      to: 'g_100',
      type: MessageType.text,
      text: '你好，这是测试消息',
      timestamp: 1710000000000,
      localTimestamp: 1710000000000,
      status: MessageStatus.received,
      direction: MessageDirection.receive,
      ext: {},
    );
    const selfMsg = Message(
      messageId: 'm_self',
      localId: 'm_self',
      conversationId: 'g_100',
      conversationType: ConversationType.group,
      from: 'self_1',
      to: 'g_100',
      type: MessageType.text,
      text: '收到！',
      timestamp: 1710000001000,
      localTimestamp: 1710000001000,
      status: MessageStatus.sent,
      direction: MessageDirection.send,
      ext: {},
    );

    // 覆盖历史消息加载，直接返回测试消息并写入数据层
    EmKit.instance.override(Ops.messageLoadHistory, (input) async {
      EmKit.instance.dataLayer.upsertMessages([peerMsg, selfMsg]);
      return const MessageLoadHistoryOutput(items: [peerMsg, selfMsg]);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: EmTheme.lightTheme(),
        home: const EmChatPage(
          conversationId: 'g_100',
          conversationType: ConversationType.group,
          title: '产品设计组',
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 验证 userProvider 被自动触发且包含对方与己方 senderId
    expect(requestedIds, containsAll(['peer_1', 'self_1']));
    // 群聊对方昵称已实时刷新为「林知夏」
    expect(find.text('林知夏'), findsOneWidget);
    // 两个 EmAvatar 均已注入对应的 avatarUrl
    final avatars = tester.widgetList<EmAvatar>(find.byType(EmAvatar)).toList();
    expect(avatars.length, 2);
    expect(
      avatars.map((a) => a.avatarUrl).toSet(),
      containsAll([
        'https://example.com/avatar/peer_1.png',
        'https://example.com/avatar/self_1.png',
      ]),
    );
  });

  testWidgets('修改用户资料写入 dataLayer.upsertUsers 后，聊天页与会话列表实时刷新', (tester) async {
    EmKit.instance.setup(null, const EmKitConfig());
    // 预置单聊会话与联系人
    EmKit.instance.dataLayer.setConversations([
      const Conversation(
        conversationId: 'alice',
        type: ConversationType.single,
        unreadCount: 0,
        lastMessageAt: 1710000000000,
        isPinned: false,
        isMuted: false,
        name: 'alice',
      ),
    ]);
    EmKit.instance.dataLayer.setContacts([const User(userId: 'alice')]);

    // 渲染单聊页面
    await tester.pumpWidget(
      MaterialApp(
        theme: EmTheme.lightTheme(),
        home: const EmChatPage(
          conversationId: 'alice',
          conversationType: ConversationType.single,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('alice'), findsOneWidget);

    // 模拟个人资料保存 / 对端资料更新后写回数据层
    EmKit.instance.dataLayer.upsertUsers([
      const User(
        userId: 'alice',
        nickname: '陈清禾',
        avatarUrl: 'https://example.com/avatar/alice_new.png',
      ),
    ]);
    await tester.pumpAndSettle();

    // 聊天页标题实时刷新为最新昵称
    expect(find.text('陈清禾'), findsOneWidget);
    // 会话列表与通讯录缓存同步刷新
    expect(EmKit.instance.dataLayer.conversations.first.name, '陈清禾');
    expect(
      EmKit.instance.dataLayer.conversations.first.avatarUrl,
      'https://example.com/avatar/alice_new.png',
    );
    expect(EmKit.instance.dataLayer.contacts.first.nickname, '陈清禾');
  });
}
