// emkit 真实 SDK 接入层（dart/Flutter）
// kit.setup(sdkClient, config) + kit.login(userId)
// 操作实现：message.send / message.loadHistory / conversation.loadList / conversation.markRead
// auth.login 是可拦截操作。
// 使用 im_flutter_sdk ^5.1.0

import 'dart:async';
import 'package:im_flutter_sdk/im_flutter_sdk.dart';

import 'catalog/models.dart';
import 'data_layer.dart';
import 'op.dart';

// ---- 配置 ----

typedef TokenProvider = Future<String> Function(String userId);

class KitSdkConfig {
  final TokenProvider tokenProvider;

  const KitSdkConfig({required this.tokenProvider});
}

// ---- 操作键（使用 spec/generated/dart/catalog.dart 中同名的 Op 实例） ----
// 这里直接硬编码名字字符串，与 catalog.dart Ops 类中的名字一致。
// catalog 类不能在这里直接 import（循环依赖），用字符串保证一致。

const _opAuthLogin = Op<_AuthLoginInput, void>('auth.login');
const _opConversationLoadList =
    Op<_ConversationLoadListInput, _ConversationLoadListOutput>('conversation.loadList');
const _opConversationMarkRead =
    Op<_ConversationMarkReadInput, void>('conversation.markRead');
const _opMessageSend = Op<_MessageSendInput, _MessageSendOutput>('message.send');
const _opMessageLoadHistory =
    Op<_MessageLoadHistoryInput, _MessageLoadHistoryOutput>('message.loadHistory');

// ---- 内部传输类型（与 catalog.dart 结构一致但独立定义避免循环依赖）----

class _AuthLoginInput {
  final String userId;
  const _AuthLoginInput(this.userId);
}

class _ConversationLoadListInput {
  final String? cursor;
  const _ConversationLoadListInput({this.cursor});
}

class _ConversationLoadListOutput {
  final List<Conversation> items;
  final String? nextCursor;
  const _ConversationLoadListOutput({required this.items, this.nextCursor});
}

class _ConversationMarkReadInput {
  final String conversationId;
  final String type; // 'single' | 'group'
  const _ConversationMarkReadInput({required this.conversationId, required this.type});
}

class _MessageSendInput {
  final Message message;
  const _MessageSendInput({required this.message});
}

class _MessageSendOutput {
  final Message message;
  const _MessageSendOutput({required this.message});
}

class _MessageLoadHistoryInput {
  final String conversationId;
  final String type;
  final String? beforeMessageId;
  final int limit;
  const _MessageLoadHistoryInput({
    required this.conversationId,
    required this.type,
    this.beforeMessageId,
    required this.limit,
  });
}

class _MessageLoadHistoryOutput {
  final List<Message> items;
  const _MessageLoadHistoryOutput({required this.items});
}

// ---- KitSdk：持有 SDK 引用和数据层，注册 SDK 事件 ----

class KitSdk {
  KitSdk._();

  static final KitSdk instance = KitSdk._();

  final DataLayer dataLayer = DataLayer();

  late ChatClient _client;
  late KitSdkConfig _config;
  bool _initialized = false;

  // ---- connection state stream ----
  final _connController = StreamController<String>.broadcast();
  Stream<String> get connectionStream => _connController.stream;

  void setup(ChatClient client, KitSdkConfig config) {
    _client = client;
    _config = config;
    if (_initialized) return; // 只注册一次 SDK 事件
    _initialized = true;

    // 连接事件
    _client.addConnectionEventHandler(
      'emkit',
      ConnectionEventHandler(
        onConnected: () {
          _connController.add('connected');
          // 重连后对账：重新读取会话列表 + 活跃消息窗口
          _reconcile();
        },
        onDisconnected: (code, info) {
          _connController.add('disconnected');
        },
        onDataSyncFinish: (type, error) {
          // SDK auto-syncs the conversation list after login (default dataSyncType).
          if (error == null && (type & ChatDataSyncType.conversations) != 0) {
            _reconcile();
          }
        },
        onOfflineMessageSyncFinish: () {
          _reconcile();
        },
      ),
    );

    // 消息收到事件
    _client.chatManager.addEventHandler(
      'emkit',
      ChatEventHandler(
        onMessagesReceived: (msgs) {
          for (final m in msgs) {
            dataLayer.appendMessage(m);
          }
          // 更新会话未读数（会话列表已打开则刷新）
          _refreshConvIfOpen(msgs);
        },
        onConversationsUpdate: () {
          // SDK 通知会话列表变化，重新加载
          _reloadConversations();
        },
      ),
    );

    // 消息发送状态事件（msgId 换成服务端 id 的关键回调）
    _client.chatManager.addMessageEvent(
      'emkit',
      ChatMessageEvent(
        onSuccess: (localId, serverMsg) {
          dataLayer.onMessageSendSuccess(localId, serverMsg);
        },
        onError: (localId, failedMsg, error) {
          dataLayer.onMessageSendFailed(localId, failedMsg);
        },
      ),
    );
  }

  Future<void> login(String userId) async {
    final token = await _config.tokenProvider(userId);
    await _client.loginWithToken(userId, token);
  }

  Future<void> logout() async {
    await _client.logout();
    dataLayer.clear();
  }

  Future<void> _reconcile() async {
    await _reloadConversations();
    await dataLayer.reconcileIfOpen();
  }

  Future<void> _reloadConversations() async {
    final sdkConvs = await _client.chatManager.loadAllConversations();
    final convs = await Future.wait(sdkConvs.map(chatConvToConversation));
    dataLayer.setConversations(convs);
  }

  void _refreshConvIfOpen(List<ChatMessage> msgs) {
    // 简单刷新：重新加载会话列表（包含未读数更新）
    _reloadConversations();
  }

  // ---- Op 实现（可以被 intercept/override） ----

  Future<void> runAuthLogin(_AuthLoginInput input) async {
    await login(input.userId);
    // 登录后加载会话列表
    await _reloadConversations();
  }

  Future<_ConversationLoadListOutput> runConversationLoadList(
      _ConversationLoadListInput input) async {
    await _reloadConversations();
    return _ConversationLoadListOutput(items: dataLayer.conversationList);
  }

  Future<void> runConversationMarkRead(_ConversationMarkReadInput input) async {
    await _client.chatManager
        .clearConversationUnreadMessageCount(input.conversationId);
    // 更新数据层
    final convList = dataLayer.conversationList.toList();
    final idx =
        convList.indexWhere((c) => c.conversationId == input.conversationId);
    if (idx >= 0) {
      final c = convList[idx];
      dataLayer.upsertConversation(Conversation(
        conversationId: c.conversationId,
        type: c.type,
        unreadCount: 0,
        lastMessage: c.lastMessage,
        isPinned: c.isPinned,
      ));
    }
  }

  Future<_MessageSendOutput> runMessageSend(_MessageSendInput input) async {
    final m = input.message;
    // 创建 SDK 消息
    final sdkMsg = ChatMessage.createTxtSendMessage(
      targetId: m.to,
      content: m.text ?? '',
      chatType: m.conversationId.contains('@')
          ? ChatType.GroupChat
          : ChatType.Chat,
    );
    // 写入 ext（来自拦截器修改后的 message.ext）
    if (m.ext != null) {
      sdkMsg.attributes = Map<String, dynamic>.from(m.ext!);
    }

    // 插入 sending 状态消息到数据层（主键为本地 id）
    final localId = dataLayer.insertSendingMessage(sdkMsg);

    // 发送（sendMessage 本身不更新 msgId；通过 ChatMessageEvent.onSuccess 获取服务端 id）
    await _client.chatManager.sendMessage(sdkMsg);
    // sendMessage 完成后：
    // 若 ChatMessageEvent.onSuccess 还未触发，数据层中消息仍以 localId 存储；
    // onSuccess 触发后 dataLayer.onMessageSendSuccess 会替换为服务端 id。
    // 返回当前消息快照
    final sent = dataLayer.messageWindow
        .firstWhere((msg) => msg.messageId == localId || msg.localId == localId,
            orElse: () => input.message.copyWith(
                messageId: localId, sendStatus: MessageSendStatus.sent));
    return _MessageSendOutput(message: sent);
  }

  Future<_MessageLoadHistoryOutput> runMessageLoadHistory(
      _MessageLoadHistoryInput input) async {
    final conv = await _client.chatManager.getConversation(
      input.conversationId,
      type: input.type == 'single'
          ? ChatConversationType.Chat
          : ChatConversationType.GroupChat,
    );
    if (conv == null) return const _MessageLoadHistoryOutput(items: []);

    final sdkMsgs = await conv.loadMessages(
      startMsgId: input.beforeMessageId ?? '',
      loadCount: input.limit,
      direction: ChatSearchDirection.Up,
    );
    dataLayer.prependMessages(sdkMsgs);
    return _MessageLoadHistoryOutput(
      items: sdkMsgs.map((m) => chatMsgToMessage(m)).toList(),
    );
  }
}
