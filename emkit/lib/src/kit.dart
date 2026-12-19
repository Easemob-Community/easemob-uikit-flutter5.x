import 'contact_data.dart';
import 'contact_ops.dart';
import 'fake_sdk.dart';
import 'flow.dart';
import 'flow_event.dart';
import 'intent.dart';
import 'nav_adapter.dart';
import 'op.dart';
import 'pages/request_compose_page.dart';
import 'pages/user_profile_page.dart';
import 'session.dart';
import 'step_result.dart';
import 'package:flutter/material.dart';

// ---- Op entry（类型擦除存储）----

class _OpEntry {
  Future<dynamic> Function(dynamic input) impl;
  final List<
      Future<dynamic> Function(
        dynamic input,
        Future<dynamic> Function(dynamic) next,
      )> interceptors = [];
  final List<void Function(dynamic input, dynamic output)> listeners = [];

  _OpEntry(this.impl);
}

// ---- Kit 单例 ----

/// emkit 核心单例。
/// 使用 [Kit.instance] 访问；测试前调用 [configure] 重置状态并注入依赖。
class Kit {
  Kit._internal();
  static final Kit instance = Kit._internal();

  // 注入的依赖（configure 时设置）
  late NavAdapter _adapter;
  late FakeSdk _fakeSdk;

  // 操作注册表
  final Map<String, _OpEntry> _entries = {};

  // 意图注册表
  final IntentsRegistry intents = IntentsRegistry();

  // 流程注册表
  late FlowsRegistry flows;

  // 会话表（sessionId → Session）
  final Map<String, Session> _sessions = {};

  // 流程事件监听器
  final List<void Function(FlowEvent)> _flowListeners = [];

  int _sessionCounter = 0;

  // ---- 生命周期 ----

  /// 测试前调用：注入依赖并重置所有状态。
  void configure({required NavAdapter adapter, required FakeSdk fakeSdk}) {
    _adapter = adapter;
    _fakeSdk = fakeSdk;
    _reset();
  }

  /// 清空所有状态并重新注册默认实现。
  void _reset() {
    _entries.clear();
    _sessions.clear();
    _flowListeners.clear();
    _sessionCounter = 0;
    intents.clear();
    flows = FlowsRegistry._(this);
    _init();
  }

  /// 供测试调用（等同于 _reset，但是公开的）。
  void reset() => _reset();

  void _init() {
    // 注册 contact.sendRequest 默认实现
    register<SendRequestInput, SendRequestOutput>(
      ContactOps.sendRequest,
      (input) async {
        final requestId =
            _fakeSdk.sendFriendRequest(input.userId, reason: input.reason);
        return SendRequestOutput(requestId: requestId);
      },
    );

    // 绑定 groupMember.tap → contact.add 流程
    intents.bind<GroupMemberPayload>(ContactIntents.groupMemberTap, (payload) {
      _startContactAddFlow(payload);
    });
  }

  // ---- 流程启动（内部）----

  void _startContactAddFlow(GroupMemberPayload payload) {
    final sessionId = 'session-${++_sessionCounter}';
    final data = ContactAddData(groupId: payload.groupId, userId: payload.userId);
    final session = Session(
      sessionId: sessionId,
      flowName: 'contact.add',
      data: data,
    );
    _sessions[sessionId] = session;

    flows.contactAdd.run(session).then((completed) {
      _sessions.remove(sessionId);
      _adapter.popUntilOrigin();
      if (completed) {
        _emitFlow(FlowEvent.completed(
          flowName: 'contact.add',
          sessionId: sessionId,
          output: data,
        ));
      } else {
        _emitFlow(FlowEvent.cancelled(
          flowName: 'contact.add',
          sessionId: sessionId,
        ));
      }
    }).catchError((Object error) {
      _sessions.remove(sessionId);
      _adapter.popUntilOrigin();
      _emitFlow(FlowEvent.failed(
        flowName: 'contact.add',
        sessionId: sessionId,
        error: error,
      ));
    });
  }

  // ---- 流程事件 ----

  void onFlowEvent(void Function(FlowEvent) listener) {
    _flowListeners.add(listener);
  }

  void _emitFlow(FlowEvent event) {
    for (final l in _flowListeners) {
      l(event);
    }
  }

  // ---- Op API ----

  void register<I, O>(
    Op<I, O> op,
    Future<O> Function(I input) impl,
  ) {
    _entries[op.name] = _OpEntry(
      (dynamic input) => impl(input as I),
    );
  }

  void override<I, O>(
    Op<I, O> op,
    Future<O> Function(I input) impl,
  ) {
    final entry = _entries[op.name];
    if (entry == null) throw StateError('Op ${op.name} not registered');
    entry.impl = (dynamic input) => impl(input as I);
  }

  void intercept<I, O>(
    Op<I, O> op,
    Future<O> Function(I input, Future<O> Function(I) next) fn,
  ) {
    final entry = _entries[op.name];
    if (entry == null) throw StateError('Op ${op.name} not registered');
    entry.interceptors.add(
      (dynamic input, Future<dynamic> Function(dynamic) next) =>
          fn(input as I, (I i) => next(i).then((v) => v as O)),
    );
  }

  void on<I, O>(
    Op<I, O> op,
    void Function(I input, O output) listener,
  ) {
    final entry = _entries[op.name];
    if (entry == null) throw StateError('Op ${op.name} not registered');
    entry.listeners.add(
      (dynamic input, dynamic output) => listener(input as I, output as O),
    );
  }

  Future<O> run<I, O>(Op<I, O> op, I input) async {
    final entry = _entries[op.name];
    if (entry == null) throw StateError('Op ${op.name} not registered');

    // 构建拦截器链：后注册的在最外层
    Future<dynamic> Function(dynamic) execute = entry.impl;
    for (final interceptor in entry.interceptors.reversed) {
      final inner = execute;
      execute = (dynamic i) => interceptor(i, inner);
    }

    final result = await execute(input);

    for (final listener in entry.listeners) {
      listener(input, result);
    }

    return result as O;
  }

  // ---- 内置步骤工厂（核心代码不直接调用平台导航 API，通过 _adapter）----

  EmStep makeUserProfileStep() {
    return EmStep('userProfile', (session) async {
      final data = session.data as ContactAddData;
      // push<bool>：ok 时页面 pop(true)，系统返回 pop(null)=back
      return _adapter.push<bool>(UserProfilePage(userId: data.userId));
    });
  }

  EmStep makeRequestComposeStep() {
    return EmStep('requestCompose', (session) async {
      final data = session.data as ContactAddData;
      final result = await _adapter.push<String>(
        RequestComposePage(
          initialReason: data.reason,
          onDraftChange: (r) => data.reason = r,
        ),
      );
      if (result.isOk) {
        data.reason = result.value;
      }
      return result;
    });
  }

  /// 宿主页面作为步骤：通过适配器推入页面，宿主调用 [complete] 返回结果。
  Future<StepResult<T>> presentForResult<T>(
    Widget Function(void Function(T) complete) builder,
  ) async {
    return _adapter.push<T>(
      Builder(
        builder: (context) =>
            builder((value) => Navigator.of(context).pop(value)),
      ),
    );
  }

  // ---- 会话查询（供测试和宿主调试）----

  Map<String, Session> get sessions => Map.unmodifiable(_sessions);
}

// ---- 流程注册表 ----

class FlowsRegistry {
  final Kit _kit;
  late EmFlow _contactAdd;

  FlowsRegistry._(this._kit) {
    _contactAdd = _buildContactAddFlow();
  }

  EmFlow get contactAdd => _contactAdd;

  EmFlow _buildContactAddFlow() {
    final flow = EmFlow();
    flow.addStep(EmStep('send', (session) async {
      final data = session.data as ContactAddData;
      final result = await _kit.run<SendRequestInput, SendRequestOutput>(
        ContactOps.sendRequest,
        SendRequestInput(userId: data.userId, reason: data.reason),
      );
      return StepResult.ok(result);
    }));
    return flow;
  }
}
