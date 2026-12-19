import 'package:flutter/material.dart';

import 'step_result.dart';

/// 核心与平台导航的唯一接口。
/// - [push]：推入页面，等待结果；Future 以 null 结束 = 系统返回 = back。
///   back 识别只在此处做，不在页面或流程引擎中重复。
/// - [popUntilOrigin]：流程结束后退回发起页面（Navigator 1.0 下通常已自然归位，
///   此处保留接口以便将来统一）。
abstract class NavAdapter {
  Future<StepResult<T>> push<T>(Widget page);
  Future<void> popUntilOrigin();
}

/// Flutter Navigator 1.0 实现。
/// 推入宿主 Navigator；push Future 以 null 完成即为 back，仅此一处识别系统返回。
class FlutterNavAdapter implements NavAdapter {
  final GlobalKey<NavigatorState> navigatorKey;

  FlutterNavAdapter({required this.navigatorKey});

  @override
  Future<StepResult<T>> push<T>(Widget page) async {
    final result = await navigatorKey.currentState!.push<T?>(
      MaterialPageRoute<T?>(builder: (_) => page),
    );
    // null = 系统返回（Android 返回键、手势、导航栏返回）= back
    if (result == null) return StepResult.back;
    return StepResult.ok(result);
  }

  @override
  Future<void> popUntilOrigin() async {
    // Navigator 1.0 顺序 push/pop 模型下，每个步骤页面在返回 ok 时已经自行 pop。
    // cancel/completed 时当前页面也已 pop（流程引擎从最后一个 pop 的结果得到信号）。
    // 无需额外操作；保留此方法以满足接口约定，供其他端扩展。
  }
}
