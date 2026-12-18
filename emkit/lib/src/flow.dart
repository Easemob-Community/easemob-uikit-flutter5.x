import 'flow_context.dart';
import 'step_result.dart';

typedef StepFn = Future<StepResult<dynamic>> Function(FlowContext ctx);

/// 流程中的一个步骤，id 唯一，fn 执行步骤逻辑。
class FlowStep {
  final String id;
  final StepFn fn;

  FlowStep(this.id, this.fn);
}

/// 可编辑的步骤流程。（命名为 OpFlow 以避免与 Flutter Widget Flow 冲突）
class OpFlow {
  final List<FlowStep> _steps = [];

  List<FlowStep> get steps => List.unmodifiable(_steps);

  void addStep(FlowStep step) => _steps.add(step);

  void insertBefore(String stepId, FlowStep step) {
    final idx = _indexOf(stepId);
    _steps.insert(idx, step);
  }

  void insertAfter(String stepId, FlowStep step) {
    final idx = _indexOf(stepId);
    _steps.insert(idx + 1, step);
  }

  void replace(String stepId, FlowStep step) {
    final idx = _indexOf(stepId);
    _steps[idx] = step;
  }

  void remove(String stepId) {
    final before = _steps.length;
    _steps.removeWhere((s) => s.id == stepId);
    assert(_steps.length < before, 'Step $stepId not found');
  }

  int _indexOf(String stepId) {
    final idx = _steps.indexWhere((s) => s.id == stepId);
    if (idx == -1) throw StateError('Step $stepId not found in flow');
    return idx;
  }

  /// 运行流程，返回 true=完成，false=取消。
  Future<bool> run(FlowContext ctx) async {
    int index = 0;
    while (index >= 0 && index < _steps.length) {
      final result = await _steps[index].fn(ctx);
      if (result.isOk) {
        index++;
      } else if (result.isBack) {
        if (index == 0) return false; // 第一步 back = cancel
        index--;
      } else {
        return false; // cancel
      }
    }
    return index >= _steps.length; // completed all steps
  }
}
