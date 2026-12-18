enum _Tag { ok, back, cancel }

/// 步骤返回结果：ok(value) | back | cancel
class StepResult<T> {
  final _Tag _tag;
  final T? _value;

  const StepResult._ok(T value)
      : _tag = _Tag.ok,
        _value = value;

  const StepResult._back()
      : _tag = _Tag.back,
        _value = null;

  const StepResult._cancel()
      : _tag = _Tag.cancel,
        _value = null;

  static StepResult<T> ok<T>(T value) => StepResult._ok(value);

  // ignore: prefer_constructors_over_static_methods
  static StepResult<Never> get back => const StepResult._back();

  // ignore: prefer_constructors_over_static_methods
  static StepResult<Never> get cancel => const StepResult._cancel();

  bool get isOk => _tag == _Tag.ok;
  bool get isBack => _tag == _Tag.back;
  bool get isCancel => _tag == _Tag.cancel;

  T get value {
    assert(isOk, 'StepResult is not ok');
    return _value as T;
  }

  @override
  String toString() => switch (_tag) {
        _Tag.ok => 'StepResult.ok($_value)',
        _Tag.back => 'StepResult.back',
        _Tag.cancel => 'StepResult.cancel',
      };
}
