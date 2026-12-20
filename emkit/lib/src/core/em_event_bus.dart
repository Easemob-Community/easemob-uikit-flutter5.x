import 'dart:async';

/// emkit 事件对象，携带标准事件名（见 EventNames）与对应载荷。
class EmKitEvent {
  /// 事件名称（使用 EventNames 中的常量）
  final String name;

  /// 事件载荷（与 catalog.dart 中的 *Payload 类型对应，无载荷时为 null）
  final Object? payload;

  /// 事件产生时间戳（毫秒）
  final int timestamp;

  EmKitEvent({
    required this.name,
    this.payload,
    int? timestamp,
  }) : timestamp = timestamp ?? DateTime.now().millisecondsSinceEpoch;

  @override
  String toString() => 'EmKitEvent(name: $name, payload: $payload)';
}

/// 事件监听回调类型
typedef EmEventListener = void Function(EmKitEvent event);

/// emkit 统一事件总线。
/// 遵循 AGENTS.md 约定：监听器生命周期由宿主管理，登出时不清空宿主注册的监听。
class EmEventBus {
  // 按事件名分组的监听器映射
  final Map<String, List<EmEventListener>> _listeners = {};

  // 全局通配监听器
  final List<EmEventListener> _anyListeners = [];

  // 广播流控制器，便于响应式订阅
  final StreamController<EmKitEvent> _controller =
      StreamController<EmKitEvent>.broadcast();

  /// 全局事件流
  Stream<EmKitEvent> get stream => _controller.stream;

  /// 订阅指定名称的事件，返回取消订阅函数。
  void Function() on(String eventName, EmEventListener listener) {
    final list = _listeners.putIfAbsent(eventName, () => []);
    list.add(listener);
    return () {
      list.remove(listener);
    };
  }

  /// 订阅所有事件，返回取消订阅函数。
  void Function() onAny(EmEventListener listener) {
    _anyListeners.add(listener);
    return () {
      _anyListeners.remove(listener);
    };
  }

  /// 发布事件给所有匹配监听器与事件流。
  void emit(String eventName, [Object? payload]) {
    final event = EmKitEvent(name: eventName, payload: payload);
    // 复制列表快照，避免回调中增删监听器导致并发修改异常
    final exact = List<EmEventListener>.from(_listeners[eventName] ?? const []);
    for (final listener in exact) {
      listener(event);
    }
    final any = List<EmEventListener>.from(_anyListeners);
    for (final listener in any) {
      listener(event);
    }
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  /// 仅在测试 reset 时清空所有监听。
  void clear() {
    _listeners.clear();
    _anyListeners.clear();
  }
}
