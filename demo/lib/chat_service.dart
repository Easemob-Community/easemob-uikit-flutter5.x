import 'dart:convert';
import 'dart:io';

import 'package:emkit/emkit.dart';

import 'easemob_config.dart';

/// AppServer（server-demo）返回的公开用户资料模型。
class DemoUserProfile {
  final String userId;
  final String username;
  final String nickname;
  final String avatarUrl;
  final String signature;

  const DemoUserProfile({
    required this.userId,
    required this.username,
    required this.nickname,
    this.avatarUrl = '',
    this.signature = '',
  });

  factory DemoUserProfile.fromJson(Map<String, dynamic> json) {
    final uid = (json['easemobUserId'] ?? json['userId'] ?? json['username'] ?? '') as String;
    final uname = (json['username'] ?? uid) as String;
    final nick = (json['nickname'] as String?)?.trim();
    return DemoUserProfile(
      userId: uid,
      username: uname,
      nickname: (nick != null && nick.isNotEmpty) ? nick : uname,
      avatarUrl: (json['avatarUrl'] as String?) ?? '',
      signature: (json['signature'] as String?) ?? '',
    );
  }
}

/// Demo 层与 AppServer（server-demo）交互服务。
/// 遵循分层边界：所有 AppServer 请求均在 demo 层完成，kit 仅通过 tokenProvider 与 Op override 索取能力。
class AppServerService {
  AppServerService._();

  static final AppServerService instance = AppServerService._();

  // 当前登录用户的 sessionToken（用于调用 /api/me、/api/users/search、/api/easemob/token）
  String? _sessionToken;
  // 最近一次登录拿到的环信 Token（用于 login 阶段避免重复请求 /api/login）
  String? _pendingEasemobToken;
  String? _pendingTokenUserId;
  // 缓存当前登录会话的密码（仅内存中，用于兜底 token 续期回调）
  String _password = EasemobConfig.defaultPassword;
  // 当前登录用户的最新资料
  DemoUserProfile? currentProfile;

  /// 记录当前用户输入的密码（用于后续兜底续期 token）
  void setPassword(String password) {
    _password = password;
  }

  /// 解析错误响应体中的 error 文案
  String _extractError(String raw, int statusCode) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['error'] is String) {
        return decoded['error'] as String;
      }
    } catch (_) {}
    return '请求失败 ($statusCode)';
  }

  /// 发起 HTTP JSON 请求的公共辅助方法
  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool requireAuth = false,
  }) async {
    final client = HttpClient();
    try {
      final uri = Uri.parse('${EasemobConfig.serverDemoBaseUrl}$path');
      final HttpClientRequest req;
      switch (method) {
        case 'POST':
          req = await client.postUrl(uri);
        case 'PATCH':
          req = await client.patchUrl(uri);
        default:
          req = await client.getUrl(uri);
      }
      req.headers.contentType = ContentType.json;
      if (requireAuth && _sessionToken != null && _sessionToken!.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_sessionToken');
      }
      if (body != null) {
        req.write(jsonEncode(body));
      }
      final res = await req.close();
      final raw = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException(_extractError(raw, res.statusCode));
      }
      if (raw.trim().isEmpty) return const <String, dynamic>{};
      return jsonDecode(raw) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  }

  /// 调用 `/api/login` 登录并缓存 sessionToken、用户资料与环信 Token。
  Future<DemoUserProfile> login(String username, String password) async {
    _password = password;
    final map = await _requestJson(
      'POST',
      '/api/login',
      body: {'username': username, 'password': password},
    );
    final token = map['token'] as String?;
    if (token == null || token.isEmpty) {
      throw const FormatException('server-demo 返回结果缺少 token 字段');
    }
    _sessionToken = map['sessionToken'] as String?;
    final profile = DemoUserProfile.fromJson(map);
    currentProfile = profile;
    _pendingEasemobToken = token;
    _pendingTokenUserId = profile.userId;
    return profile;
  }

  /// 一键注册并登录闭环：`/api/register` -> `/api/login` ->（若填写昵称）`PATCH /api/me`。
  Future<DemoUserProfile> registerAndLogin({
    required String username,
    required String password,
    String? nickname,
  }) async {
    await _requestJson(
      'POST',
      '/api/register',
      body: {'username': username, 'password': password},
    );
    var profile = await login(username, password);
    final trimmedNick = nickname?.trim() ?? '';
    if (trimmedNick.isNotEmpty && trimmedNick != profile.nickname) {
      profile = await updateMe(nickname: trimmedNick);
    }
    return profile;
  }

  /// 供 `EmKitConfig.tokenProvider` 调用：获取或续期当前用户的环信 Token。
  Future<String> fetchToken(String userId) async {
    // 若刚刚通过 login() 获取到对应用户的 token，直接复用一次
    if (_pendingEasemobToken != null && _pendingTokenUserId == userId) {
      final token = _pendingEasemobToken!;
      _pendingEasemobToken = null;
      _pendingTokenUserId = null;
      return token;
    }

    // 优先使用已登录的 sessionToken 换取新环信 Token
    if (_sessionToken != null && _sessionToken!.isNotEmpty) {
      final map = await _requestJson(
        'POST',
        '/api/easemob/token',
        requireAuth: true,
      );
      final token = map['token'] as String?;
      if (token != null && token.isNotEmpty) return token;
    }

    // 兜底使用用户名和密码重新登录换取 Token
    await login(userId, _password);
    final token = _pendingEasemobToken;
    _pendingEasemobToken = null;
    _pendingTokenUserId = null;
    if (token == null || token.isEmpty) {
      throw const FormatException('获取环信 Token 失败');
    }
    return token;
  }

  /// 获取当前登录用户资料（`GET /api/me`）。
  Future<DemoUserProfile> fetchMe() async {
    final map = await _requestJson('GET', '/api/me', requireAuth: true);
    final profile = DemoUserProfile.fromJson(map);
    currentProfile = profile;
    return profile;
  }

  /// 修改当前登录用户的昵称、个人签名或头像 URL（`PATCH /api/me`）。
  Future<DemoUserProfile> updateMe({
    String? nickname,
    String? signature,
    String? avatarUrl,
  }) async {
    final payload = <String, dynamic>{};
    if (nickname != null) payload['nickname'] = nickname;
    if (signature != null) payload['signature'] = signature;
    if (avatarUrl != null) payload['avatarUrl'] = avatarUrl;

    final map = await _requestJson(
      'PATCH',
      '/api/me',
      body: payload,
      requireAuth: true,
    );
    final profile = DemoUserProfile.fromJson(map);
    currentProfile = profile;
    return profile;
  }

  /// 真模糊搜索已注册用户（`GET /api/users/search?q=<keyword>`）。
  Future<List<User>> searchUsers(String keyword) async {
    final kw = keyword.trim();
    if (kw.isEmpty) return const [];
    final encoded = Uri.encodeQueryComponent(kw);
    final map = await _requestJson(
      'GET',
      '/api/users/search?q=$encoded',
      requireAuth: true,
    );
    final list = (map['users'] as List<dynamic>?) ?? const [];
    return list.whereType<Map<String, dynamic>>().map((item) {
      final profile = DemoUserProfile.fromJson(item);
      return User(
        userId: profile.userId,
        nickname: profile.nickname,
        avatarUrl: profile.avatarUrl.isNotEmpty ? profile.avatarUrl : null,
      );
    }).toList();
  }

  /// 提交消息举报记录至 AppServer（`POST /api/messages/report`，携带 Bearer sessionToken）。
  /// 环信 5.x 客户端 SDK 已不再支持消息举报，由业务 AppServer 统一承接与落盘。
  Future<Map<String, dynamic>> reportMessage({
    required String messageId,
    required String tag,
    String? reason,
    String? conversationId,
    String? conversationType,
  }) async {
    // 组装符合 server-demo `/api/messages/report` 契约的 JSON 请求体
    final payload = <String, dynamic>{
      'messageId': messageId,
      'tag': tag,
      'reason': reason ?? '',
      if (conversationId != null && conversationId.isNotEmpty)
        'conversationId': conversationId,
      if (conversationType != null && conversationType.isNotEmpty)
        'conversationType': conversationType,
    };
    // 携带 Bearer <sessionToken> 提交至 server-demo
    return _requestJson(
      'POST',
      '/api/messages/report',
      body: payload,
      requireAuth: true,
    );
  }

  /// 供 `EmKitConfig.userProvider` 调用：按 userId 列表从 AppServer 补齐用户昵称与头像
  Future<List<User>> fetchUserProfiles(List<String> userIds) async {
    final results = <User>[];
    final me = currentProfile;
    for (final uid in userIds.toSet()) {
      if (uid.isEmpty) continue;
      // 当前登录用户优先直接复用已登录资料
      if (me != null && me.userId == uid) {
        results.add(
          User(
            userId: me.userId,
            nickname: me.nickname,
            avatarUrl: me.avatarUrl.isNotEmpty ? me.avatarUrl : null,
          ),
        );
        continue;
      }
      // 通过 `/api/users/search` 精确匹配对端资料（兼容未登录或网络异常）
      if (_sessionToken == null || _sessionToken!.isEmpty) continue;
      try {
        final candidates = await searchUsers(uid);
        for (final u in candidates) {
          if (u.userId == uid) {
            results.add(u);
            break;
          }
        }
      } catch (_) {
        // 单条查询失败时忽略，避免影响其他用户资料补齐
      }
    }
    return results;
  }

  /// 清理本地 AppServer 会话态
  void logout() {
    _sessionToken = null;
    _pendingEasemobToken = null;
    _pendingTokenUserId = null;
    currentProfile = null;
  }
}
