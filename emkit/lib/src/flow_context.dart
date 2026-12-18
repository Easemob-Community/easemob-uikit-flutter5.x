/// 步骤之间通过 ctx.data 共享数据，宿主自定义数据放 ctx.data['extra']。
class FlowContext {
  final Map<String, dynamic> data;

  FlowContext([Map<String, dynamic>? data]) : data = data ?? {};
}
