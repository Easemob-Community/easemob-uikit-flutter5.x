import '../flow.dart';
import '../intent.dart';
import '../op.dart';
import 'em_action.dart';

/// 插件依赖与冲突错误。
/// 在 setup 阶段检测并立刻抛出，避免拖延到运行时才暴露问题。
class EmPluginError extends StateError {
  EmPluginError(super.message);
}

/// 插件安装时拿到的受控注册接口。
/// 与宿主公开扩展点语义一致，但会记录每项注册的插件所有者以进行冲突检测。
abstract class EmPluginApi {
  /// 当前正在安装的插件 ID
  String get pluginId;

  /// 注册操作实现（所有权归属当前插件，同 Op 冲突时报错）
  void registerOp<I, O>(
    Op<I, O> op,
    Future<O> Function(I input) impl,
  );

  /// 替换已有操作实现（同样计入所有权，替换内置插件不算冲突）
  void overrideOp<I, O>(
    Op<I, O> op,
    Future<O> Function(I input) impl,
  );

  /// 洋葱式拦截操作（多个插件可叠加拦截，后加载的在外层）
  void interceptOp<I, O>(
    Op<I, O> op,
    Future<O> Function(I input, Future<O> Function(I) next) fn,
  );

  /// 注册消息渲染器（按消息类型或自定义事件名）
  void registerMessageRenderer(String typeId, EmMessageRenderer renderer);

  /// 绑定意图处理器
  void bindIntent<P>(Intent<P> intent, void Function(P payload) handler);

  /// 注册流程定义
  void registerFlow(String flowName, EmFlow flow);

  /// 注册页面工厂（按 PageIds 常量）
  void registerPage(String pageId, Function builder);

  /// 注册菜单类扩展点过滤函数
  void registerActionsFilter<T>(String actionListId, EmActionsFilter<T> filter);

  /// 注册渲染插槽（同一插槽允许多个插件有序叠加，不互相覆盖）
  void registerSlot<T>(String slotId, EmSlotBuilder<T> builder);

  /// 添加发送前消息中间件（例如引用回复写入 ext）
  void addBeforeSendMiddleware(EmBeforeSendMiddleware middleware);

  /// 添加接收后消息中间件
  void addAfterReceiveMiddleware(EmAfterReceiveMiddleware middleware);

  /// 声明该插件在运行时需要用到的外部 Op（setup 结束时校验必须已注册）
  void declareRequiredOp(String opName);
}

/// emkit 插件接口（六端统一结构：id、version、requires、replaces、install、onLogin/onLogout）。
abstract class EmKitPlugin {
  /// 插件唯一 ID（内置插件以 builtin. 开头）
  String get id;

  /// 插件语义化版本
  String get version => '0.1.0';

  /// 依赖的其他插件 ID 列表
  List<String> get requires => const [];

  /// 显式声明要替换的插件 ID 列表（用于解决两个插件注册同一能力时的冲突）
  List<String> get replaces => const [];

  /// 是否为内置插件（内置插件被第三方插件替换不算冲突）
  bool get isBuiltin => id.startsWith('builtin.');

  /// 安装插件：通过 [api] 注册操作、渲染器、页面、流程等扩展点
  void install(EmPluginApi api);

  /// 登录成功生命周期回调
  void onLogin(String userId) {}

  /// 登出生命周期回调（清理插件内部缓存）
  void onLogout() {}
}
