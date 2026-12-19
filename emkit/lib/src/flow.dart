import 'session.dart';
import 'step_result.dart';

typedef EmStepFn = Future<StepResult<dynamic>> Function(Session session);

/// 流程中的一个步骤，id 唯一。
class EmStep {
  final String id;
  final EmStepFn fn;

  EmStep(this.id, this.fn);
}

/// 可编辑的步骤流程。
/// 命名为 EmFlow 以避免与 Flutter Widget 库的 Flow 组件冲突。
class EmFlow {
  final List<EmStep> _steps = [];

  List<EmStep> get steps => List.unmodifiable(_steps);

  void addStep(EmStep step) => _steps.add(step);

  void insertBefore(String stepId, EmStep step) {
    _steps.insert(_indexOf(stepId), step);
  }

  void insertAfter(String stepId, EmStep step) {
    _steps.insert(_indexOf(stepId) + 1, step);
  }

  void replace(String stepId, EmStep step) {
    _steps[_indexOf(stepId)] = step;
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
  /// session.stepIndex 随步骤进退实时更新。
  Future<bool> run(Session session) async {
    int index = 0;
    while (index >= 0 && index < _steps.length) {
      session.stepIndex = index;
      final result = await _steps[index].fn(session);
      if (result.isOk) {
        index++;
      } else if (result.isBack) {
        if (index == 0) return false; // 第一步 back = cancel
        index--;
      } else {
        return false; // cancel
      }
    }
    return index >= _steps.length;
  }
}
