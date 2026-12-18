import 'package:flutter/material.dart';

import 'contact_ops.dart';
import 'fake_sdk.dart';
import 'flow.dart';
import 'flow_context.dart';
import 'intent.dart';
import 'op.dart';
import 'pages/request_compose_page.dart';
import 'pages/user_profile_page.dart';
import 'step_result.dart';

/// Kit 的操作实现注册表（类型擦除存储）。
class _OpEntry {
  Future<dynamic> Function(dynamic input, FlowContext ctx) impl;
  final List<
      Future<dynamic> Function(
        dynamic input,
        Future<dynamic> Function(dynamic) next,
      )> interceptors = [];
  final List<void Function(dynamic input, dynamic output)> listeners = [];

  _OpEntry(this.impl);
}

/// emkit 的核心类。
///
/// 设计选择：通过 [navigatorKey] 操控宿主 Navigator（Navigator 1.0 push/pop）。
/// 理由：Kit 在任意时刻（如异步流程步进时）均可推送页面，不依赖即时 BuildContext；
/// 测试时只需将同一 key 传给 MaterialApp 即可。
class Kit {
  final GlobalKey<NavigatorState> navigatorKey;
  final FakeSdk fakeSdk;

  final IntentsRegistry intents = IntentsRegistry();
  late final FlowsRegistry flows;

  final Map<String, _OpEntry> _entries = {};


  Kit({required this.navigatorKey, required this.fakeSdk}) {
    flows = FlowsRegistry._(this);
    _init();
  }

  void _init() {
    // 注册 contact.sendRequest 默认实现
    register<SendRequestInput, SendRequestOutput>(
      ContactOps.sendRequest,
      (input, ctx) async {
        final requestId =
            fakeSdk.sendFriendRequest(input.userId, reason: input.reason);
        return SendRequestOutput(requestId: requestId);
      },
    );

    // 绑定 groupMember.tap → contact.add 流程
    intents.bind<GroupMemberPayload>(ContactIntents.groupMemberTap, (payload) {
      final ctx = FlowContext({
        'userId': payload.userId,
        'groupId': payload.groupId,
      });
      // 异步触发，不 await（fire-and-forget）
      flows.contactAdd.run(ctx);
    });
  }

  // ---- Op 注册 & 运行 ----

  void register<I, O>(
    Op<I, O> op,
    Future<O> Function(I input, FlowContext ctx) impl,
  ) {
    _entries[op.name] = _OpEntry(
      (dynamic input, FlowContext ctx) => impl(input as I, ctx),
    );
  }

  void override<I, O>(
    Op<I, O> op,
    Future<O> Function(I input, FlowContext ctx) impl,
  ) {
    final entry = _entries[op.name];
    if (entry == null) throw StateError('Op ${op.name} not registered');
    entry.impl = (dynamic input, FlowContext ctx) => impl(input as I, ctx);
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
    Future<dynamic> Function(dynamic) execute = (dynamic i) =>
        entry.impl(i, FlowContext());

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

  // ---- 内置步骤工厂 ----

  /// 创建 userProfile 步骤（内置步骤库，默认不在流程中）。
  FlowStep makeUserProfileStep() {
    return FlowStep('userProfile', (ctx) async {
      final result =
          await navigatorKey.currentState!.push<StepResult<dynamic>?>(
        MaterialPageRoute<StepResult<dynamic>>(
          builder: (_) => UserProfilePage(ctx: ctx),
        ),
      );
      return result ?? StepResult.back;
    });
  }

  /// 创建 requestCompose 步骤（内置步骤库，默认不在流程中）。
  /// ok 时把 reason 写入 ctx.data['reason']；back 时 ctx.data 已由页面内部更新（草稿保留）。
  FlowStep makeRequestComposeStep() {
    return FlowStep('requestCompose', (ctx) async {
      final result =
          await navigatorKey.currentState!.push<StepResult<dynamic>?>(
        MaterialPageRoute<StepResult<dynamic>>(
          builder: (_) => RequestComposePage(ctx: ctx),
        ),
      );
      final sr = result ?? StepResult.back;
      if (sr.isOk) {
        ctx.data['reason'] = sr.value as String?;
      }
      return sr;
    });
  }

  /// 宿主页面作为步骤：推入 [page] 并等待结果。
  /// 宿主页面通过 [complete] 回调返回结果；直接关闭视为 back。
  Future<StepResult<T>> presentForResult<T>(
    Widget Function(void Function(T) complete) builder,
  ) async {
    final result = await navigatorKey.currentState!.push<T?>(
      MaterialPageRoute<T?>(
        builder: (context) {
          return builder((value) => Navigator.of(context).pop(value));
        },
      ),
    );
    if (result == null) return StepResult.back;
    return StepResult.ok(result);
  }
}

/// 流程注册表，当前仅含 contactAdd。
class FlowsRegistry {
  final Kit _kit;
  late OpFlow _contactAdd;

  FlowsRegistry._(this._kit) {
    _contactAdd = _buildContactAddFlow();
  }

  OpFlow get contactAdd => _contactAdd;

  OpFlow _buildContactAddFlow() {
    final flow = OpFlow();
    // 默认只有 send 步骤（非 UI）
    flow.addStep(
      FlowStep('send', (ctx) async {
        final result = await _kit.run<SendRequestInput, SendRequestOutput>(
          ContactOps.sendRequest,
          SendRequestInput(
            userId: ctx.data['userId'] as String,
            reason: ctx.data['reason'] as String?,
          ),
        );
        ctx.data['requestId'] = result.requestId;
        return StepResult.ok(result);
      }),
    );
    return flow;
  }
}
