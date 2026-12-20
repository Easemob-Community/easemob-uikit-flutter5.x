import 'dart:io';

/// 环信 Flutter Demo 配置（仅包含客户端公开标识与本地 AppServer 地址，绝不包含任何密钥）。
class EasemobConfig {
  /// 环信测试应用 AppKey（客户端公开标识）
  static const String appKey = 'easemob-demo#support-ngi';

  /// 默认测试账号（与 E2E 规范一致）
  static const String defaultUserId = 'emkit_flutter_a';

  /// 默认测试密码（仅用于本地 server-demo 登录）
  static const String defaultPassword = 'emkit-e2e-pass';

  /// 本地 server-demo 地址（Android 模拟器使用 10.0.2.2，iOS/桌面使用 127.0.0.1）
  static String get serverDemoBaseUrl {
    if (Platform.isAndroid) {
      return 'http://10.0.2.2:3000';
    }
    return 'http://127.0.0.1:3000';
  }
}
