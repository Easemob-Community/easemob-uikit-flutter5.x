/// 一次流程运行的会话，存在 kit 单例的会话表中。
/// 页面只持有 sessionId，业务状态读写 data。
class Session {
  final String sessionId;
  final String flowName;
  int stepIndex;
  final dynamic data; // 业务方使用强类型（如 ContactAddData）访问

  Session({
    required this.sessionId,
    required this.flowName,
    required this.data,
  }) : stepIndex = 0;
}
