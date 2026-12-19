/// 流程结束事件，kit 在每个会话结束时发出。
enum FlowEventType { completed, cancelled, failed }

class FlowEvent {
  final FlowEventType type;
  final String flowName;
  final String sessionId;
  final dynamic output; // completed 时有值
  final Object? error; // failed 时有值

  const FlowEvent._({
    required this.type,
    required this.flowName,
    required this.sessionId,
    this.output,
    this.error,
  });

  factory FlowEvent.completed({
    required String flowName,
    required String sessionId,
    dynamic output,
  }) =>
      FlowEvent._(
        type: FlowEventType.completed,
        flowName: flowName,
        sessionId: sessionId,
        output: output,
      );

  factory FlowEvent.cancelled({
    required String flowName,
    required String sessionId,
  }) =>
      FlowEvent._(
        type: FlowEventType.cancelled,
        flowName: flowName,
        sessionId: sessionId,
      );

  factory FlowEvent.failed({
    required String flowName,
    required String sessionId,
    required Object error,
  }) =>
      FlowEvent._(
        type: FlowEventType.failed,
        flowName: flowName,
        sessionId: sessionId,
        error: error,
      );

  bool get isCompleted => type == FlowEventType.completed;
  bool get isCancelled => type == FlowEventType.cancelled;
  bool get isFailed => type == FlowEventType.failed;
}
