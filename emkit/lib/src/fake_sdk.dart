/// 假 SDK：记录每次 sendFriendRequest 的调用参数，返回递增 requestId。
class FakeSdk {
  final List<({String userId, String? reason})> calls = [];
  int _counter = 0;

  String sendFriendRequest(String userId, {String? reason}) {
    calls.add((userId: userId, reason: reason));
    _counter++;
    return 'req-$_counter';
  }

  void reset() {
    calls.clear();
    _counter = 0;
  }
}
