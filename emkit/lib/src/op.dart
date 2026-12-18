/// 带类型的操作键，含名字字符串。
class Op<I, O> {
  final String name;
  const Op(this.name);

  @override
  bool operator ==(Object other) => other is Op && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => 'Op($name)';
}
