import 'package:flutter/widgets.dart';

import '../generated/catalog.dart';

/// 动作样式（六端统一语义：默认 / 危险 / 主要 / 禁用）。
enum EmActionStyle {
  /// 默认样式
  normal,

  /// 危险操作样式（如删除、解散、移除）
  destructive,

  /// 主要强调样式
  primary,

  /// 禁用状态
  disabled,
}

/// 动作呈现位置（菜单 / 前滑 / 后滑 / 面板等）。
enum EmActionPlacement {
  /// 弹出菜单或底部面板
  menu,

  /// 前滑（右侧操作）
  leadingSwipe,

  /// 后滑（左侧操作）
  trailingSwipe,

  /// 顶部栏或网格面板
  grid,
}

/// 六端统一的交互动作定义。
/// 包含展示元数据与实际执行回调 [perform]，便于宿主自定义呈现层或调整动作列表。
class EmAction {
  /// 唯一动作标识（使用 catalog 中定义的常量，如 ComposerPlusActions.image）
  final String id;

  /// 显示文案
  final String label;

  /// 可选图标
  final IconData? icon;

  /// 动作样式
  final EmActionStyle style;

  /// 可选副标题
  final String? subtitle;

  /// 可选角标文案
  final String? badge;

  /// 动作位置
  final EmActionPlacement placement;

  /// 是否可见
  final bool visible;

  /// 点击触发时的执行逻辑
  final Future<void> Function() perform;

  const EmAction({
    required this.id,
    required this.label,
    this.icon,
    this.style = EmActionStyle.normal,
    this.subtitle,
    this.badge,
    this.placement = EmActionPlacement.menu,
    this.visible = true,
    required this.perform,
  });

  /// 复制并覆盖部分字段，方便宿主在菜单类扩展点中微调默认动作。
  EmAction copyWith({
    String? label,
    IconData? icon,
    EmActionStyle? style,
    String? subtitle,
    String? badge,
    EmActionPlacement? placement,
    bool? visible,
    Future<void> Function()? perform,
  }) {
    return EmAction(
      id: id,
      label: label ?? this.label,
      icon: icon ?? this.icon,
      style: style ?? this.style,
      subtitle: subtitle ?? this.subtitle,
      badge: badge ?? this.badge,
      placement: placement ?? this.placement,
      visible: visible ?? this.visible,
      perform: perform ?? this.perform,
    );
  }
}

/// 渲染类扩展点：返回 null 表示继续使用 kit 默认渲染。
typedef EmSlotBuilder<T> = Widget? Function(
  BuildContext context,
  T model,
  Widget defaultWidget,
);

/// 菜单类扩展点：传入默认动作列表，返回过滤、增删或改序后的动作列表。
typedef EmActionsFilter<T> = List<EmAction> Function(
  BuildContext context,
  T model,
  List<EmAction> defaults,
);

/// 消息内容渲染器：按消息类型或自定义事件名全局注册。
typedef EmMessageRenderer = Widget Function(
  BuildContext context,
  Message message,
);

/// 发送前中间件：可修改消息（如补充 ext）或返回 null 取消发送。
typedef EmBeforeSendMiddleware = Future<Message?> Function(Message message);

/// 接收后中间件：可改写消息或返回 null 过滤掉该条消息。
typedef EmAfterReceiveMiddleware = Future<Message?> Function(Message message);

/// 用户资料异步提供者：由宿主实现，按 userIds 批量返回用户资料。
typedef EmUserProvider = Future<List<User>> Function(List<String> userIds);
