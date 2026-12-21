import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState, Intent;
import 'package:im_flutter_sdk/im_flutter_sdk.dart' as em;

import '../flow.dart';
import '../generated/catalog.dart';
import '../intent.dart';
import '../nav_adapter.dart';
import '../op.dart';
import '../plugins/builtin_plugins.dart';
import '../session.dart';
import '../step_result.dart';
import 'em_action.dart';
import 'em_data_layer.dart';
import 'em_event_bus.dart';
import 'em_plugin.dart';

/// 宿主提供 Token 的异步回调（用于登录与 Token 即将过期自动续期）。
typedef EmTokenProvider = Future<String> Function(String userId);

/// 消息长按菜单呈现样式。
enum EmLongPressPresenterStyle {
  /// 底部面板
  bottomSheet,

  /// 气泡弹出菜单
  popupMenu,
}

/// 会话列表操作触发方式。
enum EmConversationTriggerStyle {
  /// 长按弹出菜单
  longPress,

  /// 侧滑操作按钮
  swipe,

  /// 同时启用长按与侧滑
  both,
}

/// emkit 集中注入配置（在 setup 时一次性注入，不散落全局静态变量）。
class EmKitConfig {
  /// Token 获取与续期提供者（kit 不直接请求 AppServer，由宿主决定如何获取）
  final EmTokenProvider? tokenProvider;

  /// 用户资料批量提供者
  final EmUserProvider? userProvider;

  /// 导航适配层（可不传，由 EmKitHost 自动绑定全局 NavigatorKey）
  final NavAdapter? navAdapter;

  /// 宿主显式注入的插件列表（按列表顺序加载，位于内置插件之后）
  final List<EmKitPlugin> plugins;

  /// 是否自动加载一期内置插件（默认 true）
  final bool enableBuiltinPlugins;

  /// 消息长按呈现样式（内置支持底部面板与气泡菜单切换）
  final EmLongPressPresenterStyle messageLongPressStyle;

  /// 会话列表操作触发方式（内置支持侧滑与长按切换）
  final EmConversationTriggerStyle conversationTriggerStyle;

  /// 主题主色
  final Color primaryColor;

  /// 加号面板每行图标数（默认 4）
  final int composerPlusColumns;

  /// 加号面板每页行数（默认 2）
  final int composerPlusRows;

  const EmKitConfig({
    this.tokenProvider,
    this.userProvider,
    this.navAdapter,
    this.plugins = const [],
    this.enableBuiltinPlugins = true,
    this.messageLongPressStyle = EmLongPressPresenterStyle.bottomSheet,
    this.conversationTriggerStyle = EmConversationTriggerStyle.both,
    this.primaryColor = const Color(0xFF0E8A78),
    this.composerPlusColumns = 4,
    this.composerPlusRows = 2,
  });
}

/// 内部 Op 注册项，保存默认实现、拦截器链、结果监听与所有者信息。
class _EmOpEntry {
  Future<dynamic> Function(dynamic input) impl;
  String owner;
  final List<
      Future<dynamic> Function(
        dynamic input,
        Future<dynamic> Function(dynamic) next,
      )> interceptors = [];
  final List<void Function(dynamic input, dynamic output)> listeners = [];

  _EmOpEntry(this.impl, {required this.owner});
}

/// 插件安装上下文实现：记录注册来源并执行冲突检测。
class _EmPluginApiImpl implements EmPluginApi {
  final EmKit _kit;
  final EmKitPlugin _plugin;

  _EmPluginApiImpl(this._kit, this._plugin);

  @override
  String get pluginId => _plugin.id;

  @override
  void registerOp<I, O>(Op<I, O> op, Future<O> Function(I input) impl) {
    _kit._registerOpWithOwner(op, impl, owner: _plugin.id, replaces: _plugin.replaces);
  }

  @override
  void overrideOp<I, O>(Op<I, O> op, Future<O> Function(I input) impl) {
    _kit._registerOpWithOwner(op, impl, owner: _plugin.id, replaces: _plugin.replaces);
  }

  @override
  void interceptOp<I, O>(
    Op<I, O> op,
    Future<O> Function(I input, Future<O> Function(I) next) fn,
  ) {
    _kit.intercept(op, fn);
  }

  @override
  void registerMessageRenderer(String typeId, EmMessageRenderer renderer) {
    _kit._registerMessageRendererWithOwner(
      typeId,
      renderer,
      owner: _plugin.id,
      replaces: _plugin.replaces,
    );
  }

  @override
  void bindIntent<P>(Intent<P> intent, void Function(P payload) handler) {
    _kit.intents.bind(intent, handler);
  }

  @override
  void registerFlow(String flowName, EmFlow flow) {
    _kit.registerFlow(flowName, flow);
  }

  @override
  void registerPage(String pageId, Function builder) {
    _kit._registerPageWithOwner(
      pageId,
      builder,
      owner: _plugin.id,
      replaces: _plugin.replaces,
    );
  }

  @override
  void registerActionsFilter<T>(String actionListId, EmActionsFilter<T> filter) {
    _kit.registerActionsFilter<T>(actionListId, filter);
  }

  @override
  void registerSlot<T>(String slotId, EmSlotBuilder<T> builder) {
    _kit.registerSlot<T>(slotId, builder);
  }

  @override
  void addBeforeSendMiddleware(EmBeforeSendMiddleware middleware) {
    _kit.addBeforeSendMiddleware(middleware);
  }

  @override
  void addAfterReceiveMiddleware(EmAfterReceiveMiddleware middleware) {
    _kit.addAfterReceiveMiddleware(middleware);
  }

  @override
  void declareRequiredOp(String opName) {
    _kit._requiredOps.add(opName);
  }
}

/// 环信 UIKit 5.x Flutter 端核心单例。
/// 管理数据层、操作注册表、插件机制、意图路由、流程会话表、事件总线与 SDK 生命周期。
class EmKit {
  EmKit._internal();

  /// 全局唯一单例
  static final EmKit instance = EmKit._internal();

  /// 数据层内存视图
  final EmDataLayer dataLayer = EmDataLayer();

  /// 事件总线（登出时不清空宿主监听）
  final EmEventBus events = EmEventBus();

  /// 命名意图注册表
  final IntentsRegistry intents = IntentsRegistry();

  // SDK 客户端引用（可为空以支持无原生通道的纯单元/Widget 测试）
  em.ChatClient? _client;

  // 当前配置
  EmKitConfig _config = const EmKitConfig();

  // 导航适配层
  NavAdapter? _navAdapter;

  // 是否已挂载 SDK 监听（避免重复挂载）
  bool _sdkListenersAttached = false;

  // 当前登录用户 ID
  String? _currentUserId;

  // 操作注册表
  final Map<String, _EmOpEntry> _ops = {};

  // 流程注册表（flowName -> EmFlow）
  final Map<String, EmFlow> _flows = {};

  // 流程会话表（sessionId -> Session）
  final Map<String, Session> _sessions = {};
  int _sessionSeq = 0;

  // 已加载的插件列表与 ID 集合
  final List<EmKitPlugin> _plugins = [];
  final Set<String> _loadedPluginIds = {};

  // 插件声明的依赖 Op 集合（setup 末尾统一校验）
  final Set<String> _requiredOps = {};

  // 消息渲染器注册表（typeId -> renderer）与所有权表
  final Map<String, EmMessageRenderer> _messageRenderers = {};
  final Map<String, String> _messageRendererOwners = {};

  // 页面工厂注册表（pageId -> builder）与所有权表
  final Map<String, Function> _pages = {};
  final Map<String, String> _pageOwners = {};

  // 菜单类扩展点（actionListId -> filters）
  final Map<String, List<Function>> _actionFilters = {};

  // 渲染插槽（slotId -> 多个 builder 有序叠加，不互相覆盖）
  final Map<String, List<Function>> _slots = {};

  // 收发消息中间件管道
  final List<EmBeforeSendMiddleware> _beforeSendMiddlewares = [];
  final List<EmAfterReceiveMiddleware> _afterReceiveMiddlewares = [];

  // 发送中消息等待服务端确认的 Completer（localId -> Completer<Message>）
  final Map<String, Completer<Message>> _pendingSends = {};

  // 已发送的 SDK ChatMessage 缓存（便于 resend / downloadAttachment / translate / combine）
  final Map<String, em.ChatMessage> _sdkMessageCache = {};

  // 合并转发消息本地明细缓存（combineMsgId -> List<Message>，用于无 SDK 单测与离线查看回退）
  final Map<String, List<Message>> _combineMessagesCache = {};

  /// 附件上传进度响应式状态（messageId/localId -> 0..100），供图片/视频/文件/语音气泡实时展示发送上传进度
  final ValueNotifier<Map<String, int>> attachmentUploadProgress =
      ValueNotifier<Map<String, int>>(const {});

  /// 更新指定消息的附件上传进度（0..100）
  void setAttachmentUploadProgress(String messageId, int progress) {
    final clamped = progress.clamp(0, 100);
    final next = Map<String, int>.from(attachmentUploadProgress.value);
    next[messageId] = clamped;
    attachmentUploadProgress.value = Map<String, int>.unmodifiable(next);
  }

  /// 清除指定消息的附件上传进度状态
  void clearAttachmentUploadProgress(String messageId) {
    if (!attachmentUploadProgress.value.containsKey(messageId)) return;
    final next = Map<String, int>.from(attachmentUploadProgress.value);
    next.remove(messageId);
    attachmentUploadProgress.value = Map<String, int>.unmodifiable(next);
  }

  /// 附件下载进度响应式状态（messageId -> 0..100），供图片/视频/文件/语音气泡实时展示下载进度
  final ValueNotifier<Map<String, int>> attachmentDownloadProgress =
      ValueNotifier<Map<String, int>>(const {});

  /// 更新指定消息的附件下载进度（0..100）
  void setAttachmentDownloadProgress(String messageId, int progress) {
    final clamped = progress.clamp(0, 100);
    final next = Map<String, int>.from(attachmentDownloadProgress.value);
    next[messageId] = clamped;
    attachmentDownloadProgress.value = Map<String, int>.unmodifiable(next);
  }

  /// 清除指定消息的附件下载进度状态
  void clearAttachmentDownloadProgress(String messageId) {
    if (!attachmentDownloadProgress.value.containsKey(messageId)) return;
    final next = Map<String, int>.from(attachmentDownloadProgress.value);
    next.remove(messageId);
    attachmentDownloadProgress.value = Map<String, int>.unmodifiable(next);
  }

  /// 触发消息附件下载并自动维护进度状态与内存消息刷新
  Future<String> downloadAttachmentWithProgress(Message message) async {
    final messageId = message.messageId;
    // 防止同一消息重复并发下载
    if (attachmentDownloadProgress.value.containsKey(messageId)) {
      return message.attachment?.localPath ?? '';
    }
    setAttachmentDownloadProgress(messageId, 0);
    try {
      final out = await run(
        Ops.messageDownloadAttachment,
        MessageDownloadAttachmentInput(messageId: messageId),
      );
      clearAttachmentDownloadProgress(messageId);
      // 若返回的 localPath 非空，同步刷新数据层中的消息对象，驱动气泡切换为已下载态
      if (out.localPath.isNotEmpty) {
        final current = dataLayer.findMessage(messageId) ?? message;
        final att = current.attachment;
        if (att != null && att.localPath != out.localPath) {
          final updated = Message(
            messageId: current.messageId,
            localId: current.localId,
            conversationId: current.conversationId,
            conversationType: current.conversationType,
            from: current.from,
            to: current.to,
            type: current.type,
            text: current.text,
            attachment: Attachment(
              remoteUrl: att.remoteUrl,
              localPath: out.localPath,
              thumbnailUrl: att.thumbnailUrl,
              fileName: att.fileName,
              mimeType: att.mimeType,
              sizeBytes: att.sizeBytes,
              width: att.width,
              height: att.height,
              durationMs: att.durationMs,
            ),
            location: current.location,
            card: current.card,
            timestamp: current.timestamp,
            localTimestamp: current.localTimestamp,
            status: current.status,
            direction: current.direction,
            ext: current.ext,
          );
          dataLayer.upsertMessage(updated);
        }
      }
      return out.localPath;
    } catch (e) {
      clearAttachmentDownloadProgress(messageId);
      emitFeedback('error', '附件下载失败：$e');
      rethrow;
    }
  }

  /// 当前配置只读访问
  EmKitConfig get config => _config;

  /// 当前已绑定的 SDK 客户端
  em.ChatClient? get client => _client;

  /// 当前已登录用户 ID
  String? get currentUserId => _currentUserId ?? _client?.currentUserId;

  /// 当前导航适配层
  NavAdapter? get navAdapter => _navAdapter;

  /// 当前活跃流程会话表只读视图
  Map<String, Session> get sessions => Map.unmodifiable(_sessions);

  /// 已加载插件只读列表
  List<EmKitPlugin> get plugins => List.unmodifiable(_plugins);

  /// 动态绑定导航适配层（例如由 EmKitHost 在构建时自动绑定）
  void attachNavAdapter(NavAdapter adapter) {
    _navAdapter = adapter;
  }

  // ==================== 初始化与生命周期 ====================

  /// 接入已初始化的环信 5.x SDK，完成数据层、核心 Op、内置插件、宿主插件与默认流程的初始化。
  /// 在纯单元测试或 Widget 测试中可将 [client] 传为 null。
  void setup(em.ChatClient? client, [EmKitConfig config = const EmKitConfig()]) {
    _client = client;
    _config = config;
    if (config.navAdapter != null) {
      _navAdapter = config.navAdapter;
    }

    // 清理旧的注册状态（保留 events 上的宿主监听器，符合 AGENTS.md 约定）
    _ops.clear();
    _flows.clear();
    _sessions.clear();
    _plugins.clear();
    _loadedPluginIds.clear();
    _requiredOps.clear();
    _messageRenderers.clear();
    _messageRendererOwners.clear();
    _pages.clear();
    _pageOwners.clear();
    _actionFilters.clear();
    _slots.clear();
    _beforeSendMiddlewares.clear();
    _afterReceiveMiddlewares.clear();
    _pendingSends.clear();
    _sdkMessageCache.clear();
    _combineMessagesCache.clear();
    attachmentUploadProgress.value = const {};
    attachmentDownloadProgress.value = const {};
    intents.clear();

    // 1. 注册 kit 核心数据层 Op、默认内置流程与默认意图
    _registerCoreOps();
    _registerDefaultFlows();
    _registerDefaultIntents();

    // 2. 安装默认内置插件（包含一期与二期全部内置插件，均可被宿主插件通过 replaces 替换）
    if (config.enableBuiltinPlugins) {
      for (final plugin in createBuiltinPlugins(this)) {
        _installPlugin(plugin);
      }
    }

    // 3. 按顺序安装宿主显式传入的插件
    for (final plugin in config.plugins) {
      _installPlugin(plugin);
    }

    // 4. setup 结束时校验插件声明的所需 Op 均已注册
    for (final opName in _requiredOps) {
      if (!_ops.containsKey(opName)) {
        throw EmPluginError('setup 校验失败：所需操作 "$opName" 尚未注册');
      }
    }

    // 6. 注册 SDK 事件监听（若传入了真实 SDK）
    if (_client != null) {
      _attachSdkListeners(_client!);
    }
  }

  /// 彻底重置单例状态（仅供测试使用）。
  void reset() {
    _detachSdkListeners();
    _client = null;
    _config = const EmKitConfig();
    _navAdapter = null;
    _currentUserId = null;
    _ops.clear();
    _flows.clear();
    _sessions.clear();
    _sessionSeq = 0;
    _plugins.clear();
    _loadedPluginIds.clear();
    _requiredOps.clear();
    _messageRenderers.clear();
    _messageRendererOwners.clear();
    _pages.clear();
    _pageOwners.clear();
    _actionFilters.clear();
    _slots.clear();
    _beforeSendMiddlewares.clear();
    _afterReceiveMiddlewares.clear();
    _pendingSends.clear();
    _sdkMessageCache.clear();
    _combineMessagesCache.clear();
    attachmentUploadProgress.value = const {};
    attachmentDownloadProgress.value = const {};
    intents.clear();
    events.clear();
    dataLayer.clear();
  }

  /// 通过 kit 登录指定用户（实际执行可拦截的 auth.login 操作）。
  Future<void> login(String userId) {
    return run(Ops.authLogin, AuthLoginInput(userId: userId));
  }

  /// 通过 kit 登出当前用户（实际执行可拦截的 auth.logout 操作）。
  Future<void> logout() {
    return run<void, void>(Ops.authLogout, null);
  }

  // ==================== 插件安装与冲突检测 ====================

  void _installPlugin(EmKitPlugin plugin) {
    // 校验重复安装
    if (_loadedPluginIds.contains(plugin.id)) {
      throw EmPluginError('插件 "${plugin.id}" 已安装，请勿重复注入');
    }
    // 校验插件依赖
    for (final dep in plugin.requires) {
      if (!_loadedPluginIds.contains(dep)) {
        throw EmPluginError('插件 "${plugin.id}" 依赖插件 "$dep"，但后者尚未安装');
      }
    }
    final api = _EmPluginApiImpl(this, plugin);
    plugin.install(api);
    _plugins.add(plugin);
    _loadedPluginIds.add(plugin.id);
  }

  bool _canReplaceOwner(String existingOwner, String newOwner, List<String> replaces) {
    // 宿主直接配置永远优先级最高；内置插件与 core 允许被插件替换；同一插件内部更新允许
    if (newOwner == 'host' || existingOwner == 'core') return true;
    if (existingOwner == newOwner) return true;
    if (existingOwner.startsWith('builtin.')) return true;
    if (replaces.contains(existingOwner)) return true;
    return false;
  }

  void _registerOpWithOwner<I, O>(
    Op<I, O> op,
    Future<O> Function(I input) impl, {
    required String owner,
    List<String> replaces = const [],
  }) {
    final existing = _ops[op.name];
    if (existing != null && !_canReplaceOwner(existing.owner, owner, replaces)) {
      throw EmPluginError(
        '操作 "${op.name}" 注册冲突：插件 "$owner" 与已注册插件 "${existing.owner}" 冲突，'
        '请在配置中通过 replaces 显式声明替换',
      );
    }
    if (existing != null) {
      existing.impl = (dynamic input) => impl(input as I);
      existing.owner = owner;
    } else {
      _ops[op.name] = _EmOpEntry(
        (dynamic input) => impl(input as I),
        owner: owner,
      );
    }
  }

  void _registerMessageRendererWithOwner(
    String typeId,
    EmMessageRenderer renderer, {
    required String owner,
    List<String> replaces = const [],
  }) {
    final existingOwner = _messageRendererOwners[typeId];
    if (existingOwner != null &&
        !_canReplaceOwner(existingOwner, owner, replaces)) {
      throw EmPluginError(
        '消息渲染器 "$typeId" 冲突：插件 "$owner" 与 "$existingOwner" 冲突，'
        '请使用 replaces 显式声明替换',
      );
    }
    _messageRenderers[typeId] = renderer;
    _messageRendererOwners[typeId] = owner;
  }

  void _registerPageWithOwner(
    String pageId,
    Function builder, {
    required String owner,
    List<String> replaces = const [],
  }) {
    final existingOwner = _pageOwners[pageId];
    if (existingOwner != null &&
        !_canReplaceOwner(existingOwner, owner, replaces)) {
      throw EmPluginError(
        '页面 "$pageId" 注册冲突：插件 "$owner" 与 "$existingOwner" 冲突，'
        '请使用 replaces 显式声明替换',
      );
    }
    _pages[pageId] = builder;
    _pageOwners[pageId] = owner;
  }

  // ==================== Op 公开 API（四档介入） ====================

  /// 注册操作实现（宿主调用）
  void register<I, O>(Op<I, O> op, Future<O> Function(I input) impl) {
    _registerOpWithOwner(op, impl, owner: 'host');
  }

  /// 替换已有操作实现（不调用 next 的 intercept 简写）
  void override<I, O>(Op<I, O> op, Future<O> Function(I input) impl) {
    final entry = _ops[op.name];
    if (entry == null) {
      throw StateError('操作 ${op.name} 尚未注册，无法 override');
    }
    entry.impl = (dynamic input) => impl(input as I);
    entry.owner = 'host';
  }

  /// 洋葱式拦截操作：可改输入、改输出或取消执行，后注册的在最外层
  void intercept<I, O>(
    Op<I, O> op,
    Future<O> Function(I input, Future<O> Function(I) next) fn,
  ) {
    final entry = _ops[op.name];
    if (entry == null) {
      throw StateError('操作 ${op.name} 尚未注册，无法 intercept');
    }
    entry.interceptors.add(
      (dynamic input, Future<dynamic> Function(dynamic) next) =>
          fn(input as I, (I i) => next(i).then((v) => v as O)),
    );
  }

  /// 观察操作执行结果（只读监听）
  void on<I, O>(Op<I, O> op, void Function(I input, O output) listener) {
    final entry = _ops[op.name];
    if (entry == null) {
      throw StateError('操作 ${op.name} 尚未注册，无法监听');
    }
    entry.listeners.add(
      (dynamic input, dynamic output) => listener(input as I, output as O),
    );
  }

  /// 执行命名操作，自动经过洋葱拦截器链并派发 op.started / op.finished 事件。
  Future<O> run<I, O>(Op<I, O> op, I input) async {
    final entry = _ops[op.name];
    if (entry == null) {
      throw StateError('操作 ${op.name} 尚未注册');
    }

    events.emit(EventNames.opStarted, OpStartedPayload(op: op.name));

    // 构建洋葱式调用链：正序逐层包裹，使后注册的拦截器位于最外层
    Future<dynamic> Function(dynamic) execute = entry.impl;
    for (final interceptor in entry.interceptors) {
      final inner = execute;
      execute = (dynamic i) => interceptor(i, inner);
    }

    try {
      final result = await execute(input);
      for (final listener in entry.listeners) {
        listener(input, result);
      }
      events.emit(EventNames.opFinished, OpFinishedPayload(op: op.name));
      return result as O;
    } catch (e) {
      events.emit(
        EventNames.opFinished,
        OpFinishedPayload(op: op.name, errorCode: e.toString()),
      );
      rethrow;
    }
  }

  // ==================== 扩展点：渲染器、菜单、插槽、中间件 ====================

  /// 宿主全局注册消息渲染器
  void registerMessageRenderer(String typeId, EmMessageRenderer renderer) {
    _registerMessageRendererWithOwner(typeId, renderer, owner: 'host');
  }

  /// 查找指定消息类型的渲染器
  EmMessageRenderer? getMessageRenderer(String typeId) =>
      _messageRenderers[typeId];

  /// 宿主注册页面工厂
  void registerPage(String pageId, Function builder) {
    _registerPageWithOwner(pageId, builder, owner: 'host');
  }

  /// 获取已注册的页面工厂
  Function? getPageBuilder(String pageId) => _pages[pageId];

  /// 注册菜单类扩展点过滤函数
  void registerActionsFilter<T>(String actionListId, EmActionsFilter<T> filter) {
    _actionFilters.putIfAbsent(actionListId, () => []).add(filter);
  }

  /// 应用已注册的所有菜单类扩展点过滤函数，返回最终可见动作列表
  List<EmAction> resolveActions<T>(
    String actionListId,
    BuildContext context,
    T model,
    List<EmAction> defaults,
  ) {
    var current = List<EmAction>.from(defaults);
    final filters = _actionFilters[actionListId] ?? const [];
    for (final f in filters) {
      if (f is EmActionsFilter<T>) {
        current = f(context, model, current);
      }
    }
    return current.where((a) => a.visible).toList();
  }

  /// 注册渲染插槽（支持同一插槽注册多个渲染器并按注册顺序叠加，不互相覆盖）
  void registerSlot<T>(String slotId, EmSlotBuilder<T> builder) {
    _slots.putIfAbsent(slotId, () => []).add(builder);
  }

  /// 渲染指定插槽；若同一插槽有多个渲染器返回非空组件，则按顺序纵向叠加；全部返回 null 时使用默认组件
  Widget renderSlot<T>(
    String slotId,
    BuildContext context,
    T model,
    Widget defaultWidget,
  ) {
    final builders = _slots[slotId];
    if (builders == null || builders.isEmpty) {
      return defaultWidget;
    }
    final rendered = <Widget>[];
    for (final builder in builders) {
      if (builder is EmSlotBuilder<T>) {
        final w = builder(context, model, defaultWidget);
        if (w != null) {
          rendered.add(w);
        }
      }
    }
    if (rendered.isEmpty) return defaultWidget;
    if (rendered.length == 1) return rendered.first;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rendered,
    );
  }

  /// 添加发送前消息中间件
  void addBeforeSendMiddleware(EmBeforeSendMiddleware middleware) {
    _beforeSendMiddlewares.add(middleware);
  }

  /// 添加接收后消息中间件
  void addAfterReceiveMiddleware(EmAfterReceiveMiddleware middleware) {
    _afterReceiveMiddlewares.add(middleware);
  }

  /// 派发“后续期功能暂未开放”事件，交由宿主统一提示
  void emitFeatureUnavailable(String featureId) {
    events.emit(
      EventNames.featureUnavailable,
      FeatureUnavailablePayload(feature: featureId),
    );
  }

  /// 派发通用反馈事件（kit 不直接弹 Toast）
  void emitFeedback(String kind, String messageKey) {
    events.emit(
      EventNames.feedback,
      FeedbackPayload(kind: kind, messageKey: messageKey),
    );
  }

  // ==================== 流程与页面跳转辅助 ====================

  /// 注册流程
  void registerFlow(String flowName, EmFlow flow) {
    _flows[flowName] = flow;
  }

  /// 获取已注册流程（宿主可调用 insertBefore / insertAfter / replace / remove）
  EmFlow? getFlow(String flowName) => _flows[flowName];

  /// 宿主页面推入并等待返回结果（直接关闭视为 back）
  Future<StepResult<T>> presentForResult<T>(
    Widget Function(void Function(T value) complete) builder,
  ) async {
    final adapter = _navAdapter;
    if (adapter == null) {
      throw StateError('NavAdapter 尚未绑定，请先挂载 EmKitHost 或在 setup 中传入 navAdapter');
    }
    return adapter.push<T>(
      Builder(
        builder: (context) =>
            builder((value) => Navigator.of(context).pop<T>(value)),
      ),
    );
  }

  /// 运行指定名称的流程，并统一管理会话表与 flow.* 结束事件。
  Future<bool> runFlow(String flowName, Object data) async {
    final flow = _flows[flowName];
    if (flow == null) {
      throw StateError('流程 "$flowName" 未注册');
    }
    final sessionId = 'em-session-${++_sessionSeq}';
    final session = Session(sessionId: sessionId, flowName: flowName, data: data);
    _sessions[sessionId] = session;

    try {
      final completed = await flow.run(session);
      _sessions.remove(sessionId);
      await _navAdapter?.popUntilOrigin();
      if (completed) {
        events.emit(
          EventNames.flowCompleted,
          FlowCompletedPayload(flow: flowName, sessionId: sessionId),
        );
      } else {
        events.emit(
          EventNames.flowCancelled,
          FlowCancelledPayload(flow: flowName, sessionId: sessionId),
        );
      }
      return completed;
    } catch (e) {
      _sessions.remove(sessionId);
      await _navAdapter?.popUntilOrigin();
      events.emit(
        EventNames.flowFailed,
        FlowFailedPayload(
          flow: flowName,
          sessionId: sessionId,
          errorCode: e.runtimeType.toString(),
          errorMessage: e.toString(),
        ),
      );
      rethrow;
    }
  }

  // ==================== SDK 事件监听挂载 ====================

  void _attachSdkListeners(em.ChatClient client) {
    if (_sdkListenersAttached) return;
    _sdkListenersAttached = true;

    // 1. 连接与 Token 生命周期事件
    client.addConnectionEventHandler(
      'emkit_core',
      em.ConnectionEventHandler(
        onConnected: () {
          events.emit(
            EventNames.connectionChanged,
            const ConnectionChangedPayload(state: ConnectionState.connected),
          );
          _reconcileAfterReconnect();
        },
        onDisconnected: (code, info) {
          events.emit(
            EventNames.connectionChanged,
            const ConnectionChangedPayload(state: ConnectionState.disconnected),
          );
        },
        onTokenWillExpire: () {
          events.emit(EventNames.authTokenWillExpire);
          _tryRenewToken();
        },
        onTokenDidExpire: () {
          events.emit(EventNames.authTokenExpired);
          _tryRenewToken();
        },
        onDataSyncFinish: (type, error) {
          if (error == null && (type & em.ChatDataSyncType.conversations) != 0) {
            _reconcileAfterReconnect();
          }
        },
        onOfflineMessageSyncFinish: () {
          _reconcileAfterReconnect();
        },
      ),
    );

    // 2. 消息与会话事件
    client.chatManager.addEventHandler(
      'emkit_core',
      em.ChatEventHandler(
        onMessagesReceived: (sdkMsgs) {
          _handleMessagesReceived(sdkMsgs);
        },
        onMessagesRecalledInfo: (infos) {
          for (final info in infos) {
            final recalledId = info.recallMessage?.msgId ?? info.recallMessageId;
            if (recalledId.isNotEmpty) {
              dataLayer.removeMessage(recalledId);
            }
          }
          _reloadConversationsSilently();
        },
        onConversationsUpdate: () {
          _reloadConversationsSilently();
        },
        // 二期：收到远端消息编辑回调，幂等更新 DataLayer 并派发 message.edited 事件
        onMessageContentChanged: (sdkMsg, operatorId, operationTime) {
          _sdkMessageCache[sdkMsg.msgId] = sdkMsg;
          final body = sdkMsg.body;
          final newText = body is em.ChatTextMessageBody ? body.content : '';
          final convId = sdkMsg.conversationId ??
              (sdkMsg.direction == em.MessageDirection.SEND
                  ? (sdkMsg.to ?? '')
                  : (sdkMsg.from ?? ''));
          dataLayer.markMessageEdited(sdkMsg.msgId, newText, operationTime);
          events.emit(
            EventNames.messageEdited,
            MessageEditedPayload(
              conversationId: convId,
              messageId: sdkMsg.msgId,
              text: newText,
              editedAt: operationTime,
            ),
          );
          _reloadConversationsSilently();
        },
        // 二期：收到消息置顶/取消置顶回调，幂等更新 DataLayer 并派发 message.pinnedChanged 事件
        onMessagePinChanged: (messageId, conversationId, pinOp, pinInfo) {
          final pinned = pinOp == em.MessagePinOperation.Pin;
          if (pinned) {
            dataLayer.addPinnedMessage(
              PinnedMessageInfo(
                messageId: messageId,
                conversationId: conversationId,
                operatorId: pinInfo.operatorId,
                pinnedAt: pinInfo.pinTime,
              ),
            );
          } else {
            dataLayer.removePinnedMessage(conversationId, messageId);
          }
          events.emit(
            EventNames.messagePinnedChanged,
            MessagePinnedChangedPayload(
              conversationId: conversationId,
              messageId: messageId,
              pinned: pinned,
              operatorId: pinInfo.operatorId,
              timestamp: pinInfo.pinTime,
            ),
          );
        },
        // 二期：收到消息表情回应变更回调，幂等更新 DataLayer 并派发 message.reactionChanged 事件
        onMessageReactionDidChange: (reactionEvents) {
          for (final evt in reactionEvents) {
            final items = evt.reactions.map(sdkReactionToCatalog).toList();
            dataLayer.setReactions(evt.messageId, items);
            events.emit(
              EventNames.messageReactionChanged,
              MessageReactionChangedPayload(
                conversationId: evt.conversationId,
                messageId: evt.messageId,
                reactions: items,
              ),
            );
          }
        },
      ),
    );

    // 3. 消息发送与附件上传/下载状态事件（将 localId 替换为服务端 msgId，并实时同步上传与下载进度）
    client.chatManager.addMessageEvent(
      'emkit_core',
      em.ChatMessageEvent(
        onProgress: (msgId, progress) {
          // 优先匹配正在下载的消息；否则匹配处于发送上传中的附件消息
          if (attachmentDownloadProgress.value.containsKey(msgId)) {
            setAttachmentDownloadProgress(msgId, progress);
          } else if (_pendingSends.containsKey(msgId) ||
              attachmentUploadProgress.value.containsKey(msgId)) {
            setAttachmentUploadProgress(msgId, progress);
          }
        },
        onSuccess: (localId, serverMsg) {
          final isPendingSend = _pendingSends.containsKey(localId);
          final catalogMsg = sdkMessageToCatalog(
            serverMsg,
            statusOverride: isPendingSend ? MessageStatus.sent : null,
            localIdOverride: localId,
          );
          _sdkMessageCache[serverMsg.msgId] = serverMsg;
          // 发送/下载成功后自动移除对应上传与下载进度条
          clearAttachmentUploadProgress(localId);
          clearAttachmentUploadProgress(serverMsg.msgId);
          clearAttachmentDownloadProgress(localId);
          clearAttachmentDownloadProgress(serverMsg.msgId);
          if (isPendingSend) {
            dataLayer.replaceLocalMessageWithServer(localId, catalogMsg);
            final pending = _pendingSends.remove(localId);
            if (pending != null && !pending.isCompleted) {
              pending.complete(catalogMsg);
            }
            _reloadConversationsSilently();
          } else {
            // 附件下载成功回调：同步最新 localPath 至活跃消息窗口
            dataLayer.upsertMessage(catalogMsg);
          }
        },
        onError: (localId, failedMsg, error) {
          // 发送/下载失败后自动移除对应上传与下载进度条
          clearAttachmentUploadProgress(localId);
          clearAttachmentUploadProgress(failedMsg.msgId);
          clearAttachmentDownloadProgress(localId);
          clearAttachmentDownloadProgress(failedMsg.msgId);
          if (_pendingSends.containsKey(localId)) {
            dataLayer.markMessageFailed(localId);
            final pending = _pendingSends.remove(localId);
            if (pending != null && !pending.isCompleted) {
              pending.completeError(error);
            }
          }
        },
      ),
    );

    // 4. 联系人与好友申请事件
    client.contactManager.addEventHandler(
      'emkit_core',
      em.ChatContactEventHandler(
        onContactInvited: (userId, reason) {
          dataLayer.upsertContactRequest(
            ContactRequest(
              userId: userId,
              nickname: dataLayer.getUser(userId)?.nickname,
              avatarUrl: dataLayer.getUser(userId)?.avatarUrl,
              reason: reason,
              timestamp: DateTime.now().millisecondsSinceEpoch,
              status: ContactRequestStatus.pending,
            ),
          );
        },
        onContactAdded: (userId) {
          dataLayer.upsertContact(
            dataLayer.getUser(userId) ?? User(userId: userId),
          );
        },
        onContactDeleted: (userId) {
          dataLayer.removeContact(userId);
        },
        onFriendRequestAccepted: (userId) {
          dataLayer.updateContactRequestStatus(
            userId,
            ContactRequestStatus.accepted,
          );
          dataLayer.upsertContact(
            dataLayer.getUser(userId) ?? User(userId: userId),
          );
        },
        onFriendRequestDeclined: (userId) {
          dataLayer.updateContactRequestStatus(
            userId,
            ContactRequestStatus.declined,
          );
        },
      ),
    );

    // 5. 群组变更事件
    client.groupManager.addEventHandler(
      'emkit_core',
      em.ChatGroupEventHandler(
        onAutoAcceptInvitationFromGroup: (groupId, inviter, inviteMessage) {
          _reloadGroupsSilently();
        },
        onGroupDestroyed: (groupId, groupName) {
          dataLayer.removeGroup(groupId);
        },
        onUserRemovedFromGroup: (groupId, groupName) {
          dataLayer.removeGroup(groupId);
        },
      ),
    );

    // 6. 二期：群话题（Thread）变更事件
    client.chatThreadManager.addEventHandler(
      'emkit_core',
      em.ChatThreadEventHandler(
        onChatThreadCreate: (evt) {
          final t = evt.chatThread;
          if (t == null) return;
          final info = sdkThreadToCatalog(t);
          dataLayer.upsertThread(info);
          events.emit(
            EventNames.threadChanged,
            ThreadChangedPayload(
              groupId: info.parentId,
              threadId: info.threadId,
              eventType: 'created',
            ),
          );
        },
        onChatThreadUpdate: (evt) {
          final t = evt.chatThread;
          if (t == null) return;
          final info = sdkThreadToCatalog(t);
          dataLayer.upsertThread(info);
          events.emit(
            EventNames.threadChanged,
            ThreadChangedPayload(
              groupId: info.parentId,
              threadId: info.threadId,
              eventType: 'updated',
            ),
          );
        },
        onChatThreadDestroy: (evt) {
          final t = evt.chatThread;
          if (t == null) return;
          dataLayer.removeThread(t.threadId);
          events.emit(
            EventNames.threadChanged,
            ThreadChangedPayload(
              groupId: t.parentId,
              threadId: t.threadId,
              eventType: 'destroyed',
            ),
          );
        },
        onUserKickOutOfChatThread: (evt) {
          final t = evt.chatThread;
          if (t == null) return;
          events.emit(
            EventNames.threadChanged,
            ThreadChangedPayload(
              groupId: t.parentId,
              threadId: t.threadId,
              eventType: 'userRemoved',
            ),
          );
        },
      ),
    );

    // 7. 用户资料变更监听：远端或己方资料更新后实时写回数据层并驱动各页面刷新
    client.userInfoManager.addEventHandler(
      'emkit_core',
      em.ChatUserInfoEventHandler(
        onSelfUserInfoUpdate: (info) {
          dataLayer.upsertUsers([_sdkUserInfoToCatalog(info)]);
        },
        onUserInfoUpdate: (infos) {
          if (infos.isEmpty) return;
          dataLayer.upsertUsers(infos.map(_sdkUserInfoToCatalog).toList());
        },
      ),
    );
  }

  /// 将环信 SDK 的 ChatUserInfo 转换为 catalog User 模型
  User _sdkUserInfoToCatalog(em.ChatUserInfo info) {
    final nick = info.nickName?.trim();
    final avatar = info.avatarUrl?.trim();
    return User(
      userId: info.userId,
      nickname: (nick != null && nick.isNotEmpty) ? nick : null,
      avatarUrl: (avatar != null && avatar.isNotEmpty) ? avatar : null,
    );
  }

  /// 批量补齐缺失用户资料：优先调用宿主配置的 userProvider，未配置时回退环信 SDK 拉取
  Future<void> ensureUserProfiles(Iterable<String> userIds) async {
    await dataLayer.ensureUsers(
      userIds,
      _config.userProvider,
      fallbackFetcher: _client != null ? _fetchUserProfilesFromSdk : null,
    );
  }

  /// 通过环信 5.x SDK userInfoManager 分批拉取远端用户资料（每次最多 100 个）
  Future<List<User>> _fetchUserProfilesFromSdk(List<String> userIds) async {
    final c = _client;
    if (c == null || userIds.isEmpty) return const [];
    final results = <User>[];
    const batchSize = 100;
    for (var i = 0; i < userIds.length; i += batchSize) {
      final end = (i + batchSize < userIds.length) ? i + batchSize : userIds.length;
      final chunk = userIds.sublist(i, end);
      try {
        final map = await c.userInfoManager.fetchUserInfoById(chunk);
        for (final entry in map.entries) {
          results.add(_sdkUserInfoToCatalog(entry.value));
        }
      } catch (_) {
        // 拉取失败时忽略，避免阻塞聊天或列表渲染
      }
    }
    return results;
  }

  void _detachSdkListeners() {
    if (!_sdkListenersAttached || _client == null) return;
    _sdkListenersAttached = false;
    _client!.removeConnectionEventHandler('emkit_core');
    _client!.chatManager.removeEventHandler('emkit_core');
    _client!.chatManager.removeMessageEvent('emkit_core');
    _client!.contactManager.removeEventHandler('emkit_core');
    _client!.groupManager.removeEventHandler('emkit_core');
    _client!.chatThreadManager.removeEventHandler('emkit_core');
    _client!.userInfoManager.removeEventHandler('emkit_core');
  }

  Future<void> _tryRenewToken() async {
    final uid = currentUserId;
    final provider = _config.tokenProvider;
    final c = _client;
    if (uid == null || provider == null || c == null) return;
    try {
      final newToken = await provider(uid);
      await c.renewToken(newToken);
    } catch (_) {
      // 续期失败由宿主监听 auth.tokenExpired 事件处理
    }
  }

  Future<void> _handleMessagesReceived(List<em.ChatMessage> sdkMsgs) async {
    final senderIds = <String>{};
    for (final sdkMsg in sdkMsgs) {
      _sdkMessageCache[sdkMsg.msgId] = sdkMsg;
      Message? msg = sdkMessageToCatalog(sdkMsg);
      // 执行接收后中间件管道
      for (final mw in _afterReceiveMiddlewares) {
        if (msg == null) break;
        msg = await mw(msg);
      }
      if (msg != null) {
        dataLayer.upsertMessage(msg);
        if (msg.from.isNotEmpty) {
          senderIds.add(msg.from);
        }
      }
    }
    // 异步补齐新消息发送者资料，驱动气泡头像与昵称实时更新
    if (senderIds.isNotEmpty) {
      unawaited(ensureUserProfiles(senderIds));
    }
    await _reloadConversationsSilently();
  }

  Future<void> _reconcileAfterReconnect() async {
    await _reloadConversationsSilently();
    final activeId = dataLayer.activeConversationId;
    final activeType = dataLayer.activeConversationType;
    if (activeId != null && activeType != null && _client != null) {
      try {
        await run(
          Ops.messageLoadHistory,
          MessageLoadHistoryInput(
            conversationId: activeId,
            type: activeType,
            limit: 30,
          ),
        );
      } catch (_) {}
    }
  }

  Future<void> _reloadConversationsSilently() async {
    if (_client == null) return;
    try {
      final sdkConvs = await _client!.chatManager.loadAllConversations();
      final items = await Future.wait(
        sdkConvs.map(
          (c) => sdkConversationToCatalog(
            c,
            cachedUser: dataLayer.getUser(c.id),
            cachedGroup: dataLayer.getGroup(c.id),
          ),
        ),
      );
      dataLayer.setConversations(items);
    } catch (_) {}
  }

  Future<void> _reloadGroupsSilently() async {
    if (_client == null) return;
    try {
      final sdkGroups = await _client!.groupManager.getJoinedGroups();
      dataLayer.setGroups(sdkGroups.map(sdkGroupToCatalog).toList());
    } catch (_) {}
  }

  em.ChatClient _requireClient(String opName) {
    final c = _client;
    if (c == null) {
      throw StateError('执行 $opName 需要已接入环信 ChatClient（请在 setup 时传入）');
    }
    return c;
  }

  // ==================== 注册全部一期核心数据层 Op ====================

  void _registerCoreOps() {
    // ---- Auth ----
    _registerOpWithOwner(Ops.authLogin, (AuthLoginInput input) async {
      // 切换用户时先清空上一个用户的数据层
      if (_currentUserId != null && _currentUserId != input.userId) {
        dataLayer.clear();
      }
      final c = _requireClient(Ops.authLogin.name);
      final provider = _config.tokenProvider;
      if (provider == null) {
        throw StateError('auth.login 需要在 EmKitConfig 中配置 tokenProvider');
      }
      events.emit(
        EventNames.connectionChanged,
        const ConnectionChangedPayload(state: ConnectionState.connecting),
      );
      final token = await provider(input.userId);
      await c.loginWithToken(input.userId, token);
      _currentUserId = input.userId;
      for (final p in _plugins) {
        p.onLogin(input.userId);
      }
      // 登录后静默补齐当前登录用户自身资料与会话列表
      unawaited(ensureUserProfiles([input.userId]));
      await _reloadConversationsSilently();
    }, owner: 'core');

    _registerOpWithOwner(Ops.authLogout, (void _) async {
      final c = _client;
      if (c != null) {
        await c.logout();
      }
      _currentUserId = null;
      _pendingSends.clear();
      _sdkMessageCache.clear();
      dataLayer.clear();
      for (final p in _plugins) {
        p.onLogout();
      }
    }, owner: 'core');

    // ---- Conversation ----
    _registerOpWithOwner(Ops.conversationLoadList,
        (ConversationLoadListInput input) async {
      final c = _client;
      if (c != null) {
        final sdkConvs = await c.chatManager.loadAllConversations();
        final items = await Future.wait(
          sdkConvs.map(
            (conv) => sdkConversationToCatalog(
              conv,
              cachedUser: dataLayer.getUser(conv.id),
              cachedGroup: dataLayer.getGroup(conv.id),
            ),
          ),
        );
        dataLayer.setConversations(items);
        // 触发宿主或 SDK 异步补齐单聊对端与当前登录用户的资料
        final profileIds = <String>{
          ...items
              .where((e) => e.type == ConversationType.single)
              .map((e) => e.conversationId),
          if (currentUserId != null && currentUserId!.isNotEmpty) currentUserId!,
        };
        unawaited(ensureUserProfiles(profileIds));
      }
      return ConversationLoadListOutput(items: dataLayer.conversations);
    }, owner: 'core');

    _registerOpWithOwner(Ops.conversationDelete,
        (ConversationDeleteInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatManager.deleteConversation(
          input.conversationId,
          deleteMessages: input.deleteMessages,
        );
      }
      dataLayer.removeConversation(input.conversationId);
      if (input.deleteMessages) {
        dataLayer.clearActiveMessages(input.conversationId);
      }
    }, owner: 'core');

    _registerOpWithOwner(Ops.conversationClearMessages,
        (ConversationClearMessagesInput input) async {
      final c = _client;
      if (c != null) {
        final conv = await c.chatManager.getConversation(
          input.conversationId,
          type: catalogConvTypeToSdk(input.type),
          createIfNeed: false,
        );
        await conv?.deleteAllMessages();
      }
      dataLayer.clearActiveMessages(input.conversationId);
      dataLayer.updateConversation(
        input.conversationId,
        unreadCount: 0,
        clearLastMessage: true,
      );
    }, owner: 'core');

    _registerOpWithOwner(Ops.conversationMarkRead,
        (ConversationMarkReadInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatManager
            .clearConversationUnreadMessageCount(input.conversationId);
      }
      dataLayer.updateConversation(input.conversationId, unreadCount: 0);
    }, owner: 'core');

    _registerOpWithOwner(Ops.conversationSetPinned,
        (ConversationSetPinnedInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatManager.pinConversation(
          conversationId: input.conversationId,
          isPinned: input.pinned,
        );
      }
      dataLayer.updateConversation(input.conversationId, isPinned: input.pinned);
    }, owner: 'core');

    _registerOpWithOwner(Ops.conversationSetMuted,
        (ConversationSetMutedInput input) async {
      final c = _client;
      if (c != null) {
        final sdkType = catalogConvTypeToSdk(input.type);
        if (input.muted) {
          await c.pushManager.setConversationSilentMode(
            conversationId: input.conversationId,
            type: sdkType,
            param: em.ChatSilentModeParam.remindType(em.ChatPushRemindType.NONE),
          );
        } else {
          await c.pushManager.removeConversationSilentMode(
            conversationId: input.conversationId,
            type: sdkType,
          );
        }
      }
      dataLayer.updateConversation(input.conversationId, isMuted: input.muted);
    }, owner: 'core');

    // ---- Message ----
    _registerOpWithOwner(Ops.messageSend, (MessageSendInput input) async {
      // 1. 先执行发送前中间件管道
      Message? msg = input.message;
      for (final mw in _beforeSendMiddlewares) {
        if (msg == null) break;
        msg = await mw(msg);
      }
      if (msg == null) {
        throw StateError('消息发送被 beforeSend 中间件取消');
      }

      final c = _client;
      if (c == null) {
        // 无真实 SDK 时（纯单测/Widget 测试）：直接写入内存数据层，保留全部二期字段（combine/quote 等）
        final sent = copyMessageWith(
          msg,
          messageId: msg.messageId.isEmpty
              ? 'local-${DateTime.now().microsecondsSinceEpoch}'
              : msg.messageId,
          timestamp: msg.timestamp > 0
              ? msg.timestamp
              : DateTime.now().millisecondsSinceEpoch,
          status: MessageStatus.sent,
        );
        dataLayer.upsertMessage(sent, forceActive: true);
        return MessageSendOutput(message: sent);
      }

      // 2. 构建对应类型的环信 SDK ChatMessage
      final sdkMsg = _buildSdkMessage(msg);
      final localId = sdkMsg.msgId;
      _sdkMessageCache[localId] = sdkMsg;

      // 3. 写入 sending 状态消息到数据层
      final sendingCatalogMsg = sdkMessageToCatalog(
        sdkMsg,
        statusOverride: MessageStatus.sending,
        localIdOverride: localId,
      );
      dataLayer.upsertMessage(sendingCatalogMsg);

      // 4. 注册等待 onSuccess/onError 的 Completer，确保返回带服务端 serverId 的消息
      final completer = Completer<Message>();
      _pendingSends[localId] = completer;

      // 附件类消息（图片/视频/文件/语音）初始化上传进度为 0%，驱动气泡立即呈现上传态
      final isAttachmentMsg = sdkMsg.body is em.ChatFileMessageBody;
      if (isAttachmentMsg) {
        setAttachmentUploadProgress(localId, 0);
      }

      try {
        await c.chatManager.sendMessage(sdkMsg);
      } catch (e) {
        _pendingSends.remove(localId);
        clearAttachmentUploadProgress(localId);
        rethrow;
      }

      try {
        // 大文件（如视频）上传耗时较长，等待服务端确认超时设为 45 秒
        final confirmed =
            await completer.future.timeout(const Duration(seconds: 45));
        return MessageSendOutput(message: confirmed);
      } on TimeoutException {
        _pendingSends.remove(localId);
        clearAttachmentUploadProgress(localId);
        final fallback = dataLayer.findMessage(localId) ?? sendingCatalogMsg;
        return MessageSendOutput(message: fallback);
      }
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageResend, (MessageResendInput input) async {
      final c = _requireClient(Ops.messageResend.name);
      final sdkMsg = _sdkMessageCache[input.messageId] ??
          await c.chatManager.loadMessage(input.messageId);
      if (sdkMsg == null) {
        throw StateError('未找到待重发消息: ${input.messageId}');
      }
      final localId = sdkMsg.msgId;
      final completer = Completer<Message>();
      _pendingSends[localId] = completer;
      // 重发附件类消息时同步初始化上传进度为 0%
      if (sdkMsg.body is em.ChatFileMessageBody) {
        setAttachmentUploadProgress(localId, 0);
      }
      try {
        await c.chatManager.resendMessage(sdkMsg);
      } catch (e) {
        _pendingSends.remove(localId);
        clearAttachmentUploadProgress(localId);
        rethrow;
      }
      try {
        final confirmed =
            await completer.future.timeout(const Duration(seconds: 15));
        return MessageResendOutput(message: confirmed);
      } on TimeoutException {
        _pendingSends.remove(localId);
        clearAttachmentUploadProgress(localId);
        return MessageResendOutput(message: sdkMessageToCatalog(sdkMsg));
      }
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageLoadHistory,
        (MessageLoadHistoryInput input) async {
      final c = _client;
      if (c == null) {
        return MessageLoadHistoryOutput(items: dataLayer.messages);
      }
      final conv = await c.chatManager.getConversation(
        input.conversationId,
        type: catalogConvTypeToSdk(input.type),
      );
      if (conv == null) {
        return const MessageLoadHistoryOutput(items: []);
      }
      final sdkMsgs = await conv.loadMessages(
        startMsgId: input.beforeMessageId ?? '',
        loadCount: input.limit,
        direction: em.ChatSearchDirection.Up,
      );
      final items = <Message>[];
      for (final sdkMsg in sdkMsgs) {
        _sdkMessageCache[sdkMsg.msgId] = sdkMsg;
        items.add(sdkMessageToCatalog(sdkMsg));
      }
      dataLayer.upsertMessages(items);
      // 收集历史消息发送者、单聊对端与当前登录用户 ID，批量补齐头像与昵称资料
      final profileIds = <String>{
        ...items.map((m) => m.from).where((id) => id.isNotEmpty),
        if (input.type == ConversationType.single) input.conversationId,
        if (currentUserId != null && currentUserId!.isNotEmpty) currentUserId!,
      };
      unawaited(ensureUserProfiles(profileIds));
      return MessageLoadHistoryOutput(items: items);
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageRecall, (MessageRecallInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatManager.recallMessage(input.messageId);
      }
      dataLayer.removeMessage(input.messageId);
      await _reloadConversationsSilently();
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageDelete, (MessageDeleteInput input) async {
      final c = _client;
      if (c != null) {
        final msg = _sdkMessageCache[input.messageId] ??
            await c.chatManager.loadMessage(input.messageId);
        final convId = msg?.conversationId ?? dataLayer.activeConversationId;
        final convType = msg != null
            ? (msg.chatType == em.ChatType.GroupChat
                ? em.ChatConversationType.GroupChat
                : em.ChatConversationType.Chat)
            : catalogConvTypeToSdk(
                dataLayer.activeConversationType ?? ConversationType.single,
              );
        if (convId != null) {
          final conv = await c.chatManager.getConversation(
            convId,
            type: convType,
            createIfNeed: false,
          );
          await conv?.deleteMessage(input.messageId);
        }
      }
      dataLayer.removeMessage(input.messageId);
      await _reloadConversationsSilently();
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageSendReadAck,
        (MessageSendReadAckInput input) async {
      final c = _client;
      if (c != null) {
        final msg = _sdkMessageCache[input.messageId] ??
            await c.chatManager.loadMessage(input.messageId);
        if (msg != null) {
          await c.chatManager.sendMessageReadReceipts([msg]);
        }
      }
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageDownloadAttachment,
        (MessageDownloadAttachmentInput input) async {
      final c = _requireClient(Ops.messageDownloadAttachment.name);
      final msg = _sdkMessageCache[input.messageId] ??
          await c.chatManager.loadMessage(input.messageId);
      if (msg == null) {
        throw StateError('未找到消息附件: ${input.messageId}');
      }
      await c.chatManager.downloadAttachment(msg);
      // 下载完成后重新加载一次消息以获取最新 localPath，并同步刷新内存数据层
      final refreshed = await c.chatManager.loadMessage(input.messageId) ?? msg;
      _sdkMessageCache[refreshed.msgId] = refreshed;
      dataLayer.upsertMessage(sdkMessageToCatalog(refreshed));
      final body = refreshed.body;
      String localPath = '';
      if (body is em.ChatFileMessageBody) {
        localPath = body.localPath;
      }
      return MessageDownloadAttachmentOutput(localPath: localPath);
    }, owner: 'core');

    // ---- Contact ----
    _registerOpWithOwner(Ops.contactLoadList, (void _) async {
      final c = _client;
      if (c != null) {
        final ids = await c.contactManager.getAllContactIds();
        final users = ids
            .map((id) => dataLayer.getUser(id) ?? User(userId: id))
            .toList();
        dataLayer.setContacts(users);
        unawaited(ensureUserProfiles(ids));
      }
      return ContactLoadListOutput(items: dataLayer.contacts);
    }, owner: 'core');

    _registerOpWithOwner(Ops.contactSearchUser,
        (ContactSearchUserInput input) async {
      final kw = input.keyword.trim();
      if (kw.isEmpty) return const ContactSearchUserOutput(items: []);
      // 默认按精确 userId 构造候选用户（宿主可通过 override 对接业务搜索接口）
      final cached = dataLayer.getUser(kw);
      return ContactSearchUserOutput(
        items: [cached ?? User(userId: kw)],
      );
    }, owner: 'core');

    _registerOpWithOwner(Ops.contactSendRequest,
        (ContactSendRequestInput input) async {
      final c = _client;
      if (c != null) {
        await c.contactManager.addContact(input.userId, reason: input.reason);
      }
    }, owner: 'core');

    _registerOpWithOwner(Ops.contactLoadRequests, (void _) async {
      return ContactLoadRequestsOutput(items: dataLayer.contactRequests);
    }, owner: 'core');

    _registerOpWithOwner(Ops.contactAcceptRequest,
        (ContactAcceptRequestInput input) async {
      final c = _client;
      if (c != null) {
        await c.contactManager.acceptInvitation(input.userId);
      }
      dataLayer.updateContactRequestStatus(
        input.userId,
        ContactRequestStatus.accepted,
      );
      dataLayer.upsertContact(
        dataLayer.getUser(input.userId) ?? User(userId: input.userId),
      );
    }, owner: 'core');

    _registerOpWithOwner(Ops.contactDeclineRequest,
        (ContactDeclineRequestInput input) async {
      final c = _client;
      if (c != null) {
        await c.contactManager.declineInvitation(input.userId);
      }
      dataLayer.updateContactRequestStatus(
        input.userId,
        ContactRequestStatus.declined,
      );
    }, owner: 'core');

    _registerOpWithOwner(Ops.contactRemove, (ContactRemoveInput input) async {
      final c = _client;
      if (c != null) {
        await c.contactManager.deleteContact(input.userId);
      }
      dataLayer.removeContact(input.userId);
    }, owner: 'core');

    // ---- Group ----
    _registerOpWithOwner(Ops.groupLoadJoined, (GroupLoadJoinedInput input) async {
      final c = _client;
      if (c != null) {
        final sdkGroups = await c.groupManager.getJoinedGroups();
        dataLayer.setGroups(sdkGroups.map(sdkGroupToCatalog).toList());
      }
      return GroupLoadJoinedOutput(items: dataLayer.groups);
    }, owner: 'core');

    _registerOpWithOwner(Ops.groupFetchInfo, (GroupFetchInfoInput input) async {
      final c = _client;
      if (c != null) {
        final g = await c.groupManager.fetchGroupInfoFromServer(input.groupId);
        final catalogGroup = sdkGroupToCatalog(g);
        dataLayer.upsertGroup(catalogGroup);
        return GroupFetchInfoOutput(group: catalogGroup);
      }
      final cached = dataLayer.getGroup(input.groupId) ??
          Group(groupId: input.groupId, memberCount: 0);
      return GroupFetchInfoOutput(group: cached);
    }, owner: 'core');

    _registerOpWithOwner(Ops.groupCreate, (GroupCreateInput input) async {
      final c = _client;
      if (c != null) {
        final created = await c.groupManager.createGroup(
          groupName: input.name,
          desc: input.description,
          inviteMembers: input.memberIds,
          configs: em.ChatGroupConfigs(
            isPublic: false,
            allowInvites: input.allowMemberInvite,
            inviteNeedConfirm: false,
          ),
        );
        // 若 SDK 创建群组返回的 owner 字段为空，使用当前登录用户 ID 兜底，确保群详情立刻识别群主权限
        final catalogGroup = sdkGroupToCatalog(created);
        dataLayer.upsertGroup(
          Group(
            groupId: catalogGroup.groupId,
            name: catalogGroup.name ?? input.name,
            description: catalogGroup.description ?? input.description,
            announcement: catalogGroup.announcement,
            ownerId: (catalogGroup.ownerId != null &&
                    catalogGroup.ownerId!.isNotEmpty)
                ? catalogGroup.ownerId
                : currentUserId,
            memberCount: catalogGroup.memberCount > 0
                ? catalogGroup.memberCount
                : input.memberIds.length + 1,
          ),
        );
        return GroupCreateOutput(groupId: created.groupId);
      }
      final fakeId = 'group-${DateTime.now().millisecondsSinceEpoch}';
      dataLayer.upsertGroup(
        Group(
          groupId: fakeId,
          name: input.name,
          description: input.description,
          ownerId: currentUserId,
          memberCount: input.memberIds.length + 1,
        ),
      );
      return GroupCreateOutput(groupId: fakeId);
    }, owner: 'core');

    _registerOpWithOwner(Ops.groupUpdateInfo,
        (GroupUpdateInfoInput input) async {
      final c = _client;
      if (c != null) {
        if (input.name != null) {
          await c.groupManager.updateGroupName(input.groupId, input.name!);
        }
        if (input.description != null) {
          await c.groupManager
              .updateGroupDesc(input.groupId, input.description!);
        }
        if (input.announcement != null) {
          await c.groupManager
              .updateGroupAnnouncement(input.groupId, input.announcement!);
        }
      }
      final old = dataLayer.getGroup(input.groupId);
      dataLayer.upsertGroup(
        Group(
          groupId: input.groupId,
          name: input.name ?? old?.name,
          description: input.description ?? old?.description,
          announcement: input.announcement ?? old?.announcement,
          ownerId: old?.ownerId,
          memberCount: old?.memberCount ?? 0,
        ),
      );
    }, owner: 'core');

    _registerOpWithOwner(Ops.groupLoadMembers,
        (GroupLoadMembersInput input) async {
      final c = _client;
      if (c != null) {
        final info = await c.groupManager.fetchGroupInfoFromServer(input.groupId);
        final cursorRes = await c.groupManager.fetchMemberListFromServer(
          input.groupId,
          cursor: input.cursor,
          pageSize: 100,
        );
        final ownerId = info.owner;
        final admins = (info.adminList ?? const <String>[]).toSet();
        final members = <GroupMember>[];
        if (ownerId != null && ownerId.isNotEmpty) {
          members.add(
            GroupMember(
              groupId: input.groupId,
              userId: ownerId,
              role: GroupMemberRole.owner,
            ),
          );
        }
        for (final adminId in admins) {
          if (adminId == ownerId) continue;
          members.add(
            GroupMember(
              groupId: input.groupId,
              userId: adminId,
              role: GroupMemberRole.admin,
            ),
          );
        }
        for (final uid in cursorRes.data) {
          if (uid == ownerId || admins.contains(uid)) continue;
          members.add(
            GroupMember(
              groupId: input.groupId,
              userId: uid,
              role: GroupMemberRole.member,
            ),
          );
        }
        dataLayer.setGroupMembers(input.groupId, members);
        return GroupLoadMembersOutput(
          items: members,
          nextCursor: cursorRes.cursor,
        );
      }
      return GroupLoadMembersOutput(
        items: dataLayer.groupMembers(input.groupId),
      );
    }, owner: 'core');

    _registerOpWithOwner(Ops.groupAddMembers,
        (GroupAddMembersInput input) async {
      final c = _client;
      if (c != null) {
        await c.groupManager.addMembers(input.groupId, input.userIds);
      }
    }, owner: 'core');

    _registerOpWithOwner(Ops.groupRemoveMembers,
        (GroupRemoveMembersInput input) async {
      final c = _client;
      if (c != null) {
        await c.groupManager.removeMembers(input.groupId, input.userIds);
      }
    }, owner: 'core');

    _registerOpWithOwner(Ops.groupSetAdmin, (GroupSetAdminInput input) async {
      final c = _client;
      if (c != null) {
        if (input.admin) {
          await c.groupManager.addAdmin(input.groupId, input.userId);
        } else {
          await c.groupManager.removeAdmin(input.groupId, input.userId);
        }
      }
    }, owner: 'core');

    _registerOpWithOwner(Ops.groupLeave, (GroupLeaveInput input) async {
      final c = _client;
      if (c != null) {
        await c.groupManager.leaveGroup(input.groupId);
      }
      dataLayer.removeGroup(input.groupId);
    }, owner: 'core');

    _registerOpWithOwner(Ops.groupDestroy, (GroupDestroyInput input) async {
      final c = _client;
      if (c != null) {
        await c.groupManager.destroyGroup(input.groupId);
      }
      dataLayer.removeGroup(input.groupId);
    }, owner: 'core');

    _registerOpWithOwner(Ops.groupTransferOwner,
        (GroupTransferOwnerInput input) async {
      final c = _client;
      if (c != null) {
        await c.groupManager.changeOwner(input.groupId, input.newOwnerId);
      }
    }, owner: 'core');

    // ==================== 二期核心数据层 Op ====================

    // ---- 消息编辑 ----
    _registerOpWithOwner(Ops.messageEdit, (MessageEditInput input) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final c = _client;
      Message? updated;
      if (c != null) {
        final modified = await c.chatManager.modifyMessage(
          messageId: input.messageId,
          msgBody: em.ChatTextMessageBody(content: input.text),
        );
        _sdkMessageCache[modified.msgId] = modified;
        updated = copyMessageWith(
          sdkMessageToCatalog(modified),
          isEdited: true,
          editedAt: now,
        );
      } else {
        final existing = dataLayer.findMessage(input.messageId);
        if (existing != null) {
          updated = copyMessageWith(
            existing,
            text: input.text,
            isEdited: true,
            editedAt: now,
          );
        }
      }
      final resultMsg = updated ??
          Message(
            messageId: input.messageId,
            localId: input.messageId,
            conversationId: dataLayer.activeConversationId ?? '',
            conversationType:
                dataLayer.activeConversationType ?? ConversationType.single,
            from: currentUserId ?? '',
            to: dataLayer.activeConversationId ?? '',
            type: MessageType.text,
            text: input.text,
            isEdited: true,
            editedAt: now,
            timestamp: now,
            localTimestamp: now,
            status: MessageStatus.sent,
            direction: MessageDirection.send,
            ext: const {},
          );
      dataLayer.upsertMessage(resultMsg);
      events.emit(
        EventNames.messageEdited,
        MessageEditedPayload(
          conversationId: resultMsg.conversationId,
          messageId: resultMsg.messageId,
          text: input.text,
          editedAt: now,
        ),
      );
      unawaited(_reloadConversationsSilently());
      return MessageEditOutput(message: resultMsg);
    }, owner: 'core');

    // ---- 消息置顶 / 取消置顶 / 拉取置顶列表 ----
    _registerOpWithOwner(Ops.messagePin, (MessagePinInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatManager.pinMessage(messageId: input.messageId);
      }
      final msg = dataLayer.findMessage(input.messageId);
      final convId = msg?.conversationId ?? dataLayer.activeConversationId ?? '';
      final now = DateTime.now().millisecondsSinceEpoch;
      final info = PinnedMessageInfo(
        messageId: input.messageId,
        conversationId: convId,
        operatorId: currentUserId ?? '',
        pinnedAt: now,
      );
      dataLayer.addPinnedMessage(info);
      events.emit(
        EventNames.messagePinnedChanged,
        MessagePinnedChangedPayload(
          conversationId: convId,
          messageId: input.messageId,
          pinned: true,
          operatorId: info.operatorId,
          timestamp: now,
        ),
      );
      return MessagePinOutput(info: info);
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageUnpin, (MessageUnpinInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatManager.unpinMessage(messageId: input.messageId);
      }
      final msg = dataLayer.findMessage(input.messageId);
      final convId = msg?.conversationId ?? dataLayer.activeConversationId ?? '';
      final now = DateTime.now().millisecondsSinceEpoch;
      dataLayer.removePinnedMessage(convId, input.messageId);
      events.emit(
        EventNames.messagePinnedChanged,
        MessagePinnedChangedPayload(
          conversationId: convId,
          messageId: input.messageId,
          pinned: false,
          operatorId: currentUserId ?? '',
          timestamp: now,
        ),
      );
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageLoadPinned,
        (MessageLoadPinnedInput input) async {
      final c = _client;
      if (c == null) {
        return MessageLoadPinnedOutput(
          items: dataLayer.getPinnedMessages(input.conversationId),
        );
      }
      final sdkMsgs = await c.chatManager.fetchPinnedMessages(
        conversationId: input.conversationId,
      );
      final infos = <PinnedMessageInfo>[];
      for (final sdkMsg in sdkMsgs) {
        _sdkMessageCache[sdkMsg.msgId] = sdkMsg;
        final mapped = sdkMessageToCatalog(sdkMsg);
        // 同步缓存到消息窗口（若属于当前会话）
        dataLayer.upsertMessage(mapped);
        em.MessagePinInfo? pinInfo;
        try {
          pinInfo = await sdkMsg.pinInfo();
        } catch (_) {}
        infos.add(
          PinnedMessageInfo(
            messageId: sdkMsg.msgId,
            conversationId: input.conversationId,
            operatorId: pinInfo?.operatorId ?? '',
            pinnedAt: pinInfo?.pinTime ?? mapped.timestamp,
          ),
        );
      }
      dataLayer.setPinnedMessages(input.conversationId, infos);
      return MessageLoadPinnedOutput(items: infos);
    }, owner: 'core');

    // ---- 逐条转发 / 合并转发 / 下载合并消息详情 ----
    _registerOpWithOwner(Ops.messageForward, (MessageForwardInput input) async {
      final forwarded = <Message>[];
      int seq = 0;
      for (final target in input.targets) {
        for (final msgId in input.messageIds) {
          final src = dataLayer.findMessage(msgId);
          if (src == null) continue;
          final now = DateTime.now().millisecondsSinceEpoch + (++seq);
          final localId = 'local-fwd-$now';
          final cloned = Message(
            messageId: localId,
            localId: localId,
            conversationId: target.conversationId,
            conversationType: target.type,
            from: currentUserId ?? '',
            to: target.conversationId,
            type: src.type,
            text: src.text,
            attachment: src.attachment,
            location: src.location,
            card: src.card,
            combine: src.combine,
            timestamp: now,
            localTimestamp: now,
            status: MessageStatus.sending,
            direction: MessageDirection.send,
            ext: const {},
          );
          final out = await run(Ops.messageSend, MessageSendInput(message: cloned));
          forwarded.add(out.message);
        }
      }
      return MessageForwardOutput(messages: forwarded);
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageForwardCombine,
        (MessageForwardCombineInput input) async {
      final sourceMsgs = input.messageIds
          .map(dataLayer.findMessage)
          .whereType<Message>()
          .toList();
      final sentList = <Message>[];
      int seq = 0;
      for (final target in input.targets) {
        final now = DateTime.now().millisecondsSinceEpoch + (++seq);
        final localId = 'local-combine-$now';
        final combineBody = CombineBody(
          title: input.title,
          summary: input.summary,
          compatibleText: input.compatibleText ?? '当前版本不支持查看合并转发消息',
        );
        final msg = Message(
          messageId: localId,
          localId: localId,
          conversationId: target.conversationId,
          conversationType: target.type,
          from: currentUserId ?? '',
          to: target.conversationId,
          type: MessageType.combine,
          combine: combineBody,
          timestamp: now,
          localTimestamp: now,
          status: MessageStatus.sending,
          direction: MessageDirection.send,
          // 在 ext 中携带源消息 ID 列表，供 _buildSdkMessage 构造 SDK Combine 消息使用
          ext: <String, String>{
            'em_combine_msg_ids': input.messageIds.join(','),
          },
        );
        final out = await run(Ops.messageSend, MessageSendInput(message: msg));
        // 缓存源消息明细，便于无 SDK 环境与离线查看
        _combineMessagesCache[out.message.messageId] = sourceMsgs;
        _combineMessagesCache[localId] = sourceMsgs;
        sentList.add(out.message);
      }
      return MessageForwardCombineOutput(messages: sentList);
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageDownloadCombine,
        (MessageDownloadCombineInput input) async {
      final c = _client;
      if (c != null) {
        em.ChatMessage? sdkMsg = _sdkMessageCache[input.messageId];
        sdkMsg ??= await c.chatManager.loadMessage(input.messageId);
        if (sdkMsg != null) {
          final detailList = await c.chatManager.fetchCombineMessageDetail(
            message: sdkMsg,
          );
          final mapped = detailList.map(sdkMessageToCatalog).toList();
          _combineMessagesCache[input.messageId] = mapped;
          return MessageDownloadCombineOutput(messages: mapped);
        }
      }
      return MessageDownloadCombineOutput(
        messages: _combineMessagesCache[input.messageId] ?? const [],
      );
    }, owner: 'core');

    // ---- 消息举报（环信 5.x 客户端 SDK 已明确不再支持消息举报，统一由业务 AppServer 承接） ----
    _registerOpWithOwner(Ops.messageReport, (MessageReportInput input) async {
      // Kit 层不调用 SDK、不直接请求 AppServer；默认仅派发 feedback 提示宿主通过 override(Ops.messageReport) 接管
      emitFeedback(
        'info',
        '消息举报由业务 AppServer 承接，请宿主通过 override(Ops.messageReport) 接管提交',
      );
    }, owner: 'core');

    // ---- 消息表情回应（Reaction） ----
    _registerOpWithOwner(Ops.messageReactionAdd,
        (MessageReactionAddInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatManager.addReaction(
          messageId: input.messageId,
          reaction: input.reaction,
        );
      }
      final selfId = currentUserId ?? 'self';
      final current = List<ReactionItem>.from(
        dataLayer.getReactions(input.messageId),
      );
      final idx = current.indexWhere((r) => r.reaction == input.reaction);
      if (idx >= 0) {
        final old = current[idx];
        if (!old.isAddedBySelf) {
          final users = List<String>.from(old.userList);
          if (!users.contains(selfId)) users.add(selfId);
          current[idx] = ReactionItem(
            reaction: old.reaction,
            count: old.count + 1,
            isAddedBySelf: true,
            userList: List<String>.unmodifiable(users),
          );
        }
      } else {
        current.add(
          ReactionItem(
            reaction: input.reaction,
            count: 1,
            isAddedBySelf: true,
            userList: <String>[selfId],
          ),
        );
      }
      dataLayer.setReactions(input.messageId, current);
      final msg = dataLayer.findMessage(input.messageId);
      events.emit(
        EventNames.messageReactionChanged,
        MessageReactionChangedPayload(
          conversationId:
              msg?.conversationId ?? dataLayer.activeConversationId ?? '',
          messageId: input.messageId,
          reactions: current,
        ),
      );
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageReactionRemove,
        (MessageReactionRemoveInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatManager.removeReaction(
          messageId: input.messageId,
          reaction: input.reaction,
        );
      }
      final selfId = currentUserId ?? 'self';
      final current = List<ReactionItem>.from(
        dataLayer.getReactions(input.messageId),
      );
      final idx = current.indexWhere((r) => r.reaction == input.reaction);
      if (idx >= 0) {
        final old = current[idx];
        if (old.isAddedBySelf) {
          final users = List<String>.from(old.userList)..remove(selfId);
          final nextCount = (old.count - 1).clamp(0, 1 << 30);
          if (nextCount == 0) {
            current.removeAt(idx);
          } else {
            current[idx] = ReactionItem(
              reaction: old.reaction,
              count: nextCount,
              isAddedBySelf: false,
              userList: List<String>.unmodifiable(users),
            );
          }
        }
      }
      dataLayer.setReactions(input.messageId, current);
      final msg = dataLayer.findMessage(input.messageId);
      events.emit(
        EventNames.messageReactionChanged,
        MessageReactionChangedPayload(
          conversationId:
              msg?.conversationId ?? dataLayer.activeConversationId ?? '',
          messageId: input.messageId,
          reactions: current,
        ),
      );
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageReactionList,
        (MessageReactionListInput input) async {
      final c = _client;
      if (c == null) {
        final all = <ReactionItem>[];
        for (final id in input.messageIds) {
          all.addAll(dataLayer.getReactions(id));
        }
        return MessageReactionListOutput(items: all);
      }
      final map = await c.chatManager.fetchReactionList(
        messageIds: input.messageIds,
        chatType: catalogConvTypeToChatType(input.type),
        groupId: input.groupId,
      );
      final all = <ReactionItem>[];
      for (final entry in map.entries) {
        final items = entry.value.map(sdkReactionToCatalog).toList();
        dataLayer.setReactions(entry.key, items);
        all.addAll(items);
      }
      return MessageReactionListOutput(items: all);
    }, owner: 'core');

    _registerOpWithOwner(Ops.messageReactionDetail,
        (MessageReactionDetailInput input) async {
      final c = _client;
      if (c == null) {
        final match = dataLayer
            .getReactions(input.messageId)
            .where((r) => r.reaction == input.reaction);
        final users = match.isNotEmpty ? match.first.userList : const <String>[];
        return MessageReactionDetailOutput(userIds: users);
      }
      final res = await c.chatManager.fetchReactionDetail(
        messageId: input.messageId,
        reaction: input.reaction,
        cursor: input.cursor,
        pageSize: input.limit,
      );
      final userIds = <String>[];
      for (final item in res.data) {
        userIds.addAll(item.userList);
      }
      return MessageReactionDetailOutput(
        userIds: userIds,
        nextCursor: res.cursor,
      );
    }, owner: 'core');

    // ---- 消息翻译 ----
    _registerOpWithOwner(Ops.messageTranslate,
        (MessageTranslateInput input) async {
      final c = _client;
      final lang = input.targetLanguages.isNotEmpty
          ? input.targetLanguages.first
          : 'zh-Hans';
      if (c == null) {
        throw StateError('翻译服务未接入或尚未初始化环信 SDK');
      }
      em.ChatMessage? sdkMsg = _sdkMessageCache[input.messageId];
      sdkMsg ??= await c.chatManager.loadMessage(input.messageId);
      if (sdkMsg == null) {
        throw StateError('未找到待翻译的消息：${input.messageId}');
      }
      final translatedMsg = await c.chatManager.translateMessage(
        msg: sdkMsg,
        languages: input.targetLanguages.isNotEmpty
            ? input.targetLanguages
            : <String>[lang],
      );
      _sdkMessageCache[translatedMsg.msgId] = translatedMsg;
      final body = translatedMsg.body;
      String translatedText = '';
      if (body is em.ChatTextMessageBody &&
          body.translations != null &&
          body.translations!.isNotEmpty) {
        translatedText =
            body.translations![lang] ?? body.translations!.values.first;
      }
      if (translatedText.isEmpty) {
        throw StateError('翻译服务未返回译文，请确认环信控制台已开通消息翻译服务');
      }
      final result = TranslationResult(
        messageId: input.messageId,
        languageCode: lang,
        translatedText: translatedText,
      );
      dataLayer.setTranslation(result);
      return MessageTranslateOutput(result: result);
    }, owner: 'core');

    // ---- 群话题（Thread） ----
    _registerOpWithOwner(Ops.threadCreate, (ThreadCreateInput input) async {
      final c = _client;
      final ChatThreadInfo info;
      if (c != null) {
        final created = await c.chatThreadManager.createChatThread(
          name: input.name,
          messageId: input.messageId,
          parentId: input.groupId,
        );
        info = sdkThreadToCatalog(created);
      } else {
        final now = DateTime.now().millisecondsSinceEpoch;
        info = ChatThreadInfo(
          threadId: 'thread-$now',
          threadName: input.name,
          parentId: input.groupId,
          messageId: input.messageId,
          ownerId: currentUserId ?? '',
          messageCount: 0,
          memberCount: 1,
          createdAt: now,
        );
      }
      dataLayer.upsertThread(info);
      events.emit(
        EventNames.threadChanged,
        ThreadChangedPayload(
          groupId: info.parentId,
          threadId: info.threadId,
          eventType: 'created',
        ),
      );
      return ThreadCreateOutput(thread: info);
    }, owner: 'core');

    _registerOpWithOwner(Ops.threadLoadList, (ThreadLoadListInput input) async {
      final c = _client;
      if (c == null) {
        return ThreadLoadListOutput(
          items: dataLayer.getThreadsForGroup(input.groupId),
        );
      }
      final res = await c.chatThreadManager.fetchChatThreadsWithParentId(
        parentId: input.groupId,
        cursor: input.cursor,
        limit: input.limit,
      );
      final items = res.data.map(sdkThreadToCatalog).toList();
      dataLayer.upsertThreads(items);
      return ThreadLoadListOutput(items: items, nextCursor: res.cursor);
    }, owner: 'core');

    _registerOpWithOwner(Ops.threadFetchDetail,
        (ThreadFetchDetailInput input) async {
      final c = _client;
      if (c != null) {
        final t = await c.chatThreadManager.fetchChatThread(
          chatThreadId: input.threadId,
        );
        if (t != null) {
          final info = sdkThreadToCatalog(t);
          dataLayer.upsertThread(info);
          return ThreadFetchDetailOutput(thread: info);
        }
      }
      final cached = dataLayer.getThread(input.threadId);
      if (cached == null) {
        throw StateError('未找到话题：${input.threadId}');
      }
      return ThreadFetchDetailOutput(thread: cached);
    }, owner: 'core');

    _registerOpWithOwner(Ops.threadUpdateName,
        (ThreadUpdateNameInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatThreadManager.updateChatThreadName(
          chatThreadId: input.threadId,
          newName: input.name,
        );
      }
      final old = dataLayer.getThread(input.threadId);
      if (old != null) {
        dataLayer.upsertThread(
          ChatThreadInfo(
            threadId: old.threadId,
            threadName: input.name,
            parentId: old.parentId,
            messageId: old.messageId,
            ownerId: old.ownerId,
            messageCount: old.messageCount,
            memberCount: old.memberCount,
            createdAt: old.createdAt,
            lastMessagePreview: old.lastMessagePreview,
            lastMessageFrom: old.lastMessageFrom,
            lastMessageAt: old.lastMessageAt,
          ),
        );
        events.emit(
          EventNames.threadChanged,
          ThreadChangedPayload(
            groupId: old.parentId,
            threadId: old.threadId,
            eventType: 'updated',
          ),
        );
      }
    }, owner: 'core');

    _registerOpWithOwner(Ops.threadLeave, (ThreadLeaveInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatThreadManager.leaveChatThread(chatThreadId: input.threadId);
      }
      final old = dataLayer.getThread(input.threadId);
      events.emit(
        EventNames.threadChanged,
        ThreadChangedPayload(
          groupId: old?.parentId ?? '',
          threadId: input.threadId,
          eventType: 'left',
        ),
      );
    }, owner: 'core');

    _registerOpWithOwner(Ops.threadDestroy, (ThreadDestroyInput input) async {
      final c = _client;
      if (c != null) {
        await c.chatThreadManager.destroyChatThread(
          chatThreadId: input.threadId,
        );
      }
      final old = dataLayer.getThread(input.threadId);
      dataLayer.removeThread(input.threadId);
      events.emit(
        EventNames.threadChanged,
        ThreadChangedPayload(
          groupId: old?.parentId ?? '',
          threadId: input.threadId,
          eventType: 'destroyed',
        ),
      );
    }, owner: 'core');
  }

  /// 将 catalog Message 转换为环信 SDK 的 ChatMessage（覆盖全部 7 种一期消息类型）。
  em.ChatMessage _buildSdkMessage(Message msg) {
    final chatType = catalogConvTypeToChatType(msg.conversationType);
    final targetId = msg.to.isNotEmpty ? msg.to : msg.conversationId;
    late final em.ChatMessage sdkMsg;

    switch (msg.type) {
      case MessageType.text:
        sdkMsg = em.ChatMessage.createTxtSendMessage(
          targetId: targetId,
          content: msg.text ?? '',
          chatType: chatType,
        );
      case MessageType.image:
        final att = msg.attachment;
        sdkMsg = em.ChatMessage.createImageSendMessage(
          targetId: targetId,
          filePath: att?.localPath ?? '',
          displayName: att?.fileName,
          fileSize: att?.sizeBytes,
          width: att?.width?.toDouble(),
          height: att?.height?.toDouble(),
          chatType: chatType,
        );
      case MessageType.voice:
        final att = msg.attachment;
        sdkMsg = em.ChatMessage.createVoiceSendMessage(
          targetId: targetId,
          filePath: att?.localPath ?? '',
          duration: ((att?.durationMs ?? 1000) / 1000).ceil(),
          fileSize: att?.sizeBytes,
          displayName: att?.fileName,
          chatType: chatType,
        );
      case MessageType.video:
        final att = msg.attachment;
        sdkMsg = em.ChatMessage.createVideoSendMessage(
          targetId: targetId,
          filePath: att?.localPath ?? '',
          displayName: att?.fileName,
          duration: ((att?.durationMs ?? 1000) / 1000).ceil(),
          fileSize: att?.sizeBytes,
          width: att?.width?.toDouble(),
          height: att?.height?.toDouble(),
          chatType: chatType,
        );
      case MessageType.file:
        final att = msg.attachment;
        sdkMsg = em.ChatMessage.createFileSendMessage(
          targetId: targetId,
          filePath: att?.localPath ?? '',
          displayName: att?.fileName,
          fileSize: att?.sizeBytes,
          chatType: chatType,
        );
      case MessageType.location:
        final loc = msg.location;
        sdkMsg = em.ChatMessage.createLocationSendMessage(
          targetId: targetId,
          latitude: loc?.latitude ?? 0,
          longitude: loc?.longitude ?? 0,
          address: loc?.address,
          buildingName: loc?.name,
          chatType: chatType,
        );
      case MessageType.userCard:
        final card = msg.card;
        final params = <String, String>{
          'userId': card?.userId ?? '',
          if (card?.nickname != null) 'nickname': card!.nickname!,
          if (card?.avatarUrl != null) 'avatarUrl': card!.avatarUrl!,
        };
        sdkMsg = em.ChatMessage.createCustomSendMessage(
          targetId: targetId,
          event: MessageTypeIds.userCard,
          params: params,
          chatType: chatType,
        );
      case MessageType.combine:
        final combine = msg.combine;
        final rawIds = msg.ext['em_combine_msg_ids'] ?? '';
        final msgIds = rawIds
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        sdkMsg = em.ChatMessage.createCombineSendMessage(
          targetId: targetId,
          title: combine?.title ?? '聊天记录',
          summary: combine?.summary ?? '',
          compatibleText: combine?.compatibleText ?? '当前版本不支持查看合并转发消息',
          msgIds: msgIds,
          chatType: chatType,
        );
    }

    // 若消息标记为群话题消息，透传给 SDK isChatThreadMessage 字段
    if (msg.ext['em_is_thread'] == 'true') {
      sdkMsg.isChatThreadMessage = true;
    }

    // 合并 ext 到 SDK attributes（过滤内部透传键，位置消息按约定写入 coordType=gcj02）
    final attrs = <String, dynamic>{...msg.ext}
      ..remove('em_combine_msg_ids')
      ..remove('em_is_thread');
    if (msg.type == MessageType.location) {
      attrs.putIfAbsent('coordType', () => 'gcj02');
    }
    if (attrs.isNotEmpty) {
      sdkMsg.attributes = attrs;
    }
    return sdkMsg;
  }

  // ==================== 默认流程与默认意图 ====================

  void _registerDefaultFlows() {
    // 1. 删除会话流程：confirm -> delete
    final deleteConvFlow = EmFlow()
      ..addStep(EmStep(ConversationDeleteFlowSteps.confirm, (session) async {
        final out = await run(
          Ops.dialogConfirm,
          const DialogConfirmInput(
            title: '删除会话',
            message: '确定要删除该会话吗？',
            confirmText: '删除',
            destructive: true,
          ),
        );
        return out.confirmed ? StepResult.ok(true) : StepResult.cancel;
      }))
      ..addStep(EmStep(ConversationDeleteFlowSteps.delete, (session) async {
        final data = session.data as ConversationDeleteFlowData;
        await run(
          Ops.conversationDelete,
          ConversationDeleteInput(
            conversationId: data.conversationId,
            type: data.type,
            deleteMessages: true,
          ),
        );
        return StepResult.ok(null);
      }));
    registerFlow(FlowNames.conversationDeleteFlow, deleteConvFlow);

    // 2. 删除好友流程：confirm -> remove
    final removeContactFlow = EmFlow()
      ..addStep(EmStep(ContactRemoveFlowSteps.confirm, (session) async {
        final out = await run(
          Ops.dialogConfirm,
          const DialogConfirmInput(
            title: '删除好友',
            message: '确定要删除该联系人吗？',
            confirmText: '删除',
            destructive: true,
          ),
        );
        return out.confirmed ? StepResult.ok(true) : StepResult.cancel;
      }))
      ..addStep(EmStep(ContactRemoveFlowSteps.remove, (session) async {
        final data = session.data as ContactRemoveFlowData;
        await run(
          Ops.contactRemove,
          ContactRemoveInput(userId: data.userId),
        );
        return StepResult.ok(null);
      }));
    registerFlow(FlowNames.contactRemoveFlow, removeContactFlow);

    // 3. 撤回消息流程：confirm -> recall
    final recallMsgFlow = EmFlow()
      ..addStep(EmStep(MessageRecallFlowSteps.confirm, (session) async {
        final out = await run(
          Ops.dialogConfirm,
          const DialogConfirmInput(
            title: '撤回消息',
            message: '确定撤回这条消息吗？',
            confirmText: '撤回',
            destructive: false,
          ),
        );
        return out.confirmed ? StepResult.ok(true) : StepResult.cancel;
      }))
      ..addStep(EmStep(MessageRecallFlowSteps.recall, (session) async {
        final data = session.data as MessageRecallFlowData;
        await run(
          Ops.messageRecall,
          MessageRecallInput(messageId: data.messageId),
        );
        return StepResult.ok(null);
      }));
    registerFlow(FlowNames.messageRecallFlow, recallMsgFlow);

    // 4. 退群流程：confirm -> leave
    final leaveGroupFlow = EmFlow()
      ..addStep(EmStep(GroupLeaveFlowSteps.confirm, (session) async {
        final out = await run(
          Ops.dialogConfirm,
          const DialogConfirmInput(
            title: '退出群聊',
            message: '确定要退出该群聊吗？',
            confirmText: '退出',
            destructive: true,
          ),
        );
        return out.confirmed ? StepResult.ok(true) : StepResult.cancel;
      }))
      ..addStep(EmStep(GroupLeaveFlowSteps.leave, (session) async {
        final data = session.data as GroupLeaveFlowData;
        await run(Ops.groupLeave, GroupLeaveInput(groupId: data.groupId));
        return StepResult.ok(null);
      }));
    registerFlow(FlowNames.groupLeaveFlow, leaveGroupFlow);

    // 5. 解散群聊流程：confirm -> destroy
    final destroyGroupFlow = EmFlow()
      ..addStep(EmStep(GroupDestroyFlowSteps.confirm, (session) async {
        final out = await run(
          Ops.dialogConfirm,
          const DialogConfirmInput(
            title: '解散群聊',
            message: '解散后所有成员将被移出，确定解散吗？',
            confirmText: '解散',
            destructive: true,
          ),
        );
        return out.confirmed ? StepResult.ok(true) : StepResult.cancel;
      }))
      ..addStep(EmStep(GroupDestroyFlowSteps.destroy, (session) async {
        final data = session.data as GroupDestroyFlowData;
        await run(Ops.groupDestroy, GroupDestroyInput(groupId: data.groupId));
        return StepResult.ok(null);
      }));
    registerFlow(FlowNames.groupDestroyFlow, destroyGroupFlow);

    // 6. 发送位置流程：pick -> send
    final sendLocationFlow = EmFlow()
      ..addStep(EmStep(MessageSendLocationFlowSteps.pick, (session) async {
        final data = session.data as _MutableLocationFlowData;
        final picked = await run<void, LocationPickOutput>(Ops.locationPick, null);
        // 若位置坐标与名称均为空，视为用户取消选择，终止流程
        if (picked.location.latitude == 0 &&
            picked.location.longitude == 0 &&
            (picked.location.name == null || picked.location.name!.isEmpty)) {
          return StepResult.cancel;
        }
        data.location = picked.location;
        return StepResult.ok(picked.location);
      }))
      ..addStep(EmStep(MessageSendLocationFlowSteps.send, (session) async {
        final data = session.data as _MutableLocationFlowData;
        final loc = data.location;
        if (loc == null) return StepResult.cancel;
        final now = DateTime.now().millisecondsSinceEpoch;
        await run(
          Ops.messageSend,
          MessageSendInput(
            message: Message(
              messageId: 'local-$now',
              localId: 'local-$now',
              conversationId: data.conversationId,
              conversationType: data.type,
              from: currentUserId ?? '',
              to: data.conversationId,
              type: MessageType.location,
              location: loc,
              timestamp: now,
              localTimestamp: now,
              status: MessageStatus.sending,
              direction: MessageDirection.send,
              ext: const {'coordType': 'gcj02'},
            ),
          ),
        );
        return StepResult.ok(null);
      }));
    registerFlow(FlowNames.messageSendLocationFlow, sendLocationFlow);

    // 7. 发送名片流程：pick -> confirm -> send
    final sendCardFlow = EmFlow()
      ..addStep(EmStep(MessageSendCardFlowSteps.pick, (session) async {
        final data = session.data as _MutableCardFlowData;
        final picked = await run(
          Ops.contactPick,
          const ContactPickInput(source: CandidateSource.contacts),
        );
        // 用户未选择联系人或点击返回取消时终止流程
        if (picked.userId.isEmpty) {
          return StepResult.cancel;
        }
        data.userId = picked.userId;
        return StepResult.ok(picked.userId);
      }))
      ..addStep(EmStep(MessageSendCardFlowSteps.confirm, (session) async {
        final data = session.data as _MutableCardFlowData;
        final out = await run(
          Ops.dialogConfirm,
          DialogConfirmInput(
            title: '发送名片',
            message: '确定发送 ${data.userId} 的个人名片吗？',
            confirmText: '发送',
            destructive: false,
          ),
        );
        return out.confirmed ? StepResult.ok(true) : StepResult.cancel;
      }))
      ..addStep(EmStep(MessageSendCardFlowSteps.send, (session) async {
        final data = session.data as _MutableCardFlowData;
        final uid = data.userId;
        if (uid == null || uid.isEmpty) return StepResult.cancel;
        final user = dataLayer.getUser(uid);
        final now = DateTime.now().millisecondsSinceEpoch;
        await run(
          Ops.messageSend,
          MessageSendInput(
            message: Message(
              messageId: 'local-$now',
              localId: 'local-$now',
              conversationId: data.conversationId,
              conversationType: data.type,
              from: currentUserId ?? '',
              to: data.conversationId,
              type: MessageType.userCard,
              card: UserCard(
                userId: uid,
                nickname: user?.nickname ?? uid,
                avatarUrl: user?.avatarUrl,
              ),
              timestamp: now,
              localTimestamp: now,
              status: MessageStatus.sending,
              direction: MessageDirection.send,
              ext: const {},
            ),
          ),
        );
        return StepResult.ok(null);
      }));
    registerFlow(FlowNames.messageSendCardFlow, sendCardFlow);
  }

  void _registerDefaultIntents() {
    // 加号面板动作统一意图分发
    intents.bind(Intents.composerPlusAction, (ComposerPlusActionPayload p) {
      switch (p.actionId) {
        case ComposerPlusActions.image:
          // 触发图片选择 Op，并将选中的有效图片逐条发送
          unawaited(_handlePlusPickImage(p));
        case ComposerPlusActions.camera:
          // 触发拍摄 Op，并将拍摄结果作为图片消息发送
          unawaited(_handlePlusCapture(p));
        case ComposerPlusActions.video:
          // 触发视频选择 Op，并将选中视频作为视频消息发送
          unawaited(_handlePlusPickVideo(p));
        case ComposerPlusActions.file:
          // 触发文件选择 Op，并将选中文件作为文件消息发送
          unawaited(_handlePlusPickFile(p));
        case ComposerPlusActions.location:
          unawaited(
            runFlow(
              FlowNames.messageSendLocationFlow,
              _MutableLocationFlowData(p.conversationId, p.type),
            ).catchError((_) => false),
          );
        case ComposerPlusActions.card:
          unawaited(
            runFlow(
              FlowNames.messageSendCardFlow,
              _MutableCardFlowData(p.conversationId, p.type),
            ).catchError((_) => false),
          );
        case ComposerPlusActions.quickReply:
          emitFeatureUnavailable(FeatureIds.quickReply);
        case ComposerPlusActions.callAudio:
          emitFeatureUnavailable(FeatureIds.callAudio);
        case ComposerPlusActions.callVideo:
          emitFeatureUnavailable(FeatureIds.callVideo);
        default:
          // 其他自定义加号动作交由宿主监听 feature.custom 处理
          events.emit(
            EventNames.featureCustom,
            FeatureCustomPayload(actionId: p.actionId),
          );
      }
    });
  }

  /// 构建并发送附件类消息（图片/视频/文件）的公共方法
  Future<void> _sendMediaFileMessage({
    required ComposerPlusActionPayload payload,
    required MessageType messageType,
    required MediaFile file,
  }) async {
    if (file.localPath.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final localId = 'local-$now';
    await run(
      Ops.messageSend,
      MessageSendInput(
        message: Message(
          messageId: localId,
          localId: localId,
          conversationId: payload.conversationId,
          conversationType: payload.type,
          from: currentUserId ?? '',
          to: payload.conversationId,
          type: messageType,
          attachment: Attachment(
            localPath: file.localPath,
            fileName: file.fileName,
            mimeType: file.mimeType,
            sizeBytes: file.sizeBytes,
            width: file.width,
            height: file.height,
            durationMs: file.durationMs,
          ),
          timestamp: now,
          localTimestamp: now,
          status: MessageStatus.sending,
          direction: MessageDirection.send,
          ext: const {},
        ),
      ),
    );
  }

  /// 处理加号面板「相册」点击：调用 Ops.mediaPickImage 并发送选中的图片
  Future<void> _handlePlusPickImage(ComposerPlusActionPayload p) async {
    try {
      final out = await run(
        Ops.mediaPickImage,
        const MediaPickImageInput(maxCount: 9),
      );
      for (final file in out.files) {
        await _sendMediaFileMessage(
          payload: p,
          messageType: MessageType.image,
          file: file,
        );
      }
    } catch (e) {
      emitFeedback('error', '发送图片失败：$e');
    }
  }

  /// 处理加号面板「拍摄」点击：调用 Ops.mediaCapture 并发送拍摄产物
  Future<void> _handlePlusCapture(ComposerPlusActionPayload p) async {
    try {
      final out = await run(
        Ops.mediaCapture,
        const MediaCaptureInput(mode: CaptureMode.photo),
      );
      await _sendMediaFileMessage(
        payload: p,
        messageType: MessageType.image,
        file: out.file,
      );
    } catch (e) {
      emitFeedback('error', '发送拍摄照片失败：$e');
    }
  }

  /// 处理加号面板「视频」点击：调用 Ops.mediaPickVideo 并发送选中视频
  Future<void> _handlePlusPickVideo(ComposerPlusActionPayload p) async {
    try {
      final out = await run<void, MediaPickVideoOutput>(
        Ops.mediaPickVideo,
        null,
      );
      await _sendMediaFileMessage(
        payload: p,
        messageType: MessageType.video,
        file: out.file,
      );
    } catch (e) {
      emitFeedback('error', '发送视频失败：$e');
    }
  }

  /// 处理加号面板「文件」点击：调用 Ops.filePick 并发送选中文件
  Future<void> _handlePlusPickFile(ComposerPlusActionPayload p) async {
    try {
      final out = await run<void, FilePickOutput>(Ops.filePick, null);
      await _sendMediaFileMessage(
        payload: p,
        messageType: MessageType.file,
        file: out.file,
      );
    } catch (e) {
      emitFeedback('error', '发送文件失败：$e');
    }
  }
}

/// 位置发送流程内部可变会话数据
class _MutableLocationFlowData {
  final String conversationId;
  final ConversationType type;
  Location? location;
  _MutableLocationFlowData(this.conversationId, this.type);
}

/// 名片发送流程内部可变会话数据
class _MutableCardFlowData {
  final String conversationId;
  final ConversationType type;
  String? userId;
  _MutableCardFlowData(this.conversationId, this.type);
}
