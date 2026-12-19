/// 命名意图键。
class Intent<P> {
  final String name;
  const Intent(this.name);

  @override
  bool operator ==(Object other) => other is Intent && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => 'Intent($name)';
}

/// 意图注册表，支持绑定和触发。
class IntentsRegistry {
  final Map<String, void Function(dynamic)> _handlers = {};

  void clear() => _handlers.clear();

  void bind<P>(Intent<P> intent, void Function(P payload) handler) {
    _handlers[intent.name] = (dynamic p) => handler(p as P);
  }

  void unbind(Intent<dynamic> intent) {
    _handlers.remove(intent.name);
  }

  void emit<P>(Intent<P> intent, P payload) {
    final handler = _handlers[intent.name];
    handler?.call(payload);
  }

  bool hasBinding(Intent<dynamic> intent) =>
      _handlers.containsKey(intent.name);
}
