import 'dart:async';

import 'package:emkit/emkit.dart';
import 'package:emkit_reaction/emkit_reaction.dart';
import 'package:emkit_thread/emkit_thread.dart';
import 'package:emkit_translate/emkit_translate.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:im_flutter_sdk/im_flutter_sdk.dart' as em;

import 'chat_service.dart';
import 'easemob_config.dart';

/// 全局导航 Key，供 emkit 的 FlutterNavAdapter 使用
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// 全局 ScaffoldMessenger Key，用于在宿主层统一展示反馈事件
final GlobalKey<ScaffoldMessengerState> appMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. 宿主负责初始化环信 5.x SDK（开启会话、联系人与已加入群组同步）
  await em.ChatClient.getInstance.init(
    em.ChatOptions.withAppKey(
      EasemobConfig.appKey,
      dataSyncType: em.ChatDataSyncType.conversations |
          em.ChatDataSyncType.contacts |
          em.ChatDataSyncType.joinedGroups,
    ),
  );
  await em.ChatClient.getInstance.startCallback();

  // 2. 将已初始化的 SDK 与配置注入 emkit（显式注入二期独立插件：表情回应、群话题、消息翻译）
  EmKit.instance.setup(
    em.ChatClient.getInstance,
    EmKitConfig(
      tokenProvider: AppServerService.instance.fetchToken,
      userProvider: AppServerService.instance.fetchUserProfiles,
      navAdapter: FlutterNavAdapter(navigatorKey: appNavigatorKey),
      plugins: [
        EmReactionPlugin(),
        EmThreadPlugin(),
        // 翻译插件优先走环信 SDK，控制台未开通翻译服务时自动回退示例译文方便演示
        EmTranslatePlugin(
          targetLanguage: 'zh-Hans',
          fallbackProvider: (text, lang) async => '【示例译文($lang)】$text',
        ),
      ],
    ),
  );

  // 3. 覆盖 contact.searchUser 对接 server-demo `/api/users/search` 真模糊搜索
  EmKit.instance.override(
    Ops.contactSearchUser,
    (ContactSearchUserInput input) async {
      final users = await AppServerService.instance.searchUsers(input.keyword);
      // 同步写入 kit 数据层缓存，便于搜索后展示昵称与头像
      EmKit.instance.dataLayer.upsertUsers(users);
      return ContactSearchUserOutput(items: users);
    },
  );

  // 3b. 覆盖 message.report 对接 server-demo `/api/messages/report`（环信 5.x SDK 不支持客户端消息举报，由业务 AppServer 承接）
  configureDemoMessageReport(EmKit.instance);

  // 4. 位置地图卡片扩展点示范：beforeSend/afterReceive 写入 ext['thumbnailUrl'] + 自定义地图卡片渲染器
  configureDemoLocationCard(EmKit.instance);

  // 5. 宿主统一处理 kit 抛出的后续期功能提示与反馈事件（kit 不直接弹 Toast）
  void showDemoSnackBar(String text) {
    final messenger = appMessengerKey.currentState;
    messenger?.clearSnackBars();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  EmKit.instance.events.on(EventNames.featureUnavailable, (event) {
    final payload = event.payload as FeatureUnavailablePayload?;
    showDemoSnackBar('「${payload?.feature ?? '该功能'}」下期见');
  });
  EmKit.instance.events.on(EventNames.feedback, (event) {
    final payload = event.payload as FeedbackPayload?;
    if (payload != null) {
      showDemoSnackBar(payload.messageKey);
    }
  });
  // 监听需要宿主或插件接入的自定义能力事件（如媒体/文件选择占位），避免点击无反馈
  EmKit.instance.events.on(EventNames.featureCustom, (event) {
    final payload = event.payload as FeatureCustomPayload?;
    final actionLabel = switch (payload?.actionId) {
      'media.pickImage' => '相册选图',
      'media.capture' => '拍摄照片',
      'media.pickVideo' => '选择视频',
      'file.pick' => '选择文件',
      'voice.record' => '语音录制',
      'location.view' => '查看位置',
      _ => payload?.actionId ?? '该能力',
    };
    showDemoSnackBar('「$actionLabel」需由宿主或插件接入原生选择器');
  });

  runApp(const FlutterDemoApp());
}

/// 环信 UIKit 5.x Flutter Demo 根组件
class FlutterDemoApp extends StatelessWidget {
  const FlutterDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '环信 IM',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      scaffoldMessengerKey: appMessengerKey,
      theme: EmTheme.lightTheme(),
      home: const DemoLoginPage(),
    );
  }
}

/// 标准登录 / 注册页（严格对齐设计稿 `01` 与 `01b`）。
/// 包含翡翠绿品牌标「环」、登录|注册分段切换、密码显隐切换、保持登录状态、注册并登录一键闭环。
class DemoLoginPage extends StatefulWidget {
  const DemoLoginPage({super.key});

  @override
  State<DemoLoginPage> createState() => _DemoLoginPageState();
}

class _DemoLoginPageState extends State<DemoLoginPage> {
  final TextEditingController _userController =
      TextEditingController(text: EasemobConfig.defaultUserId);
  final TextEditingController _passwordController =
      TextEditingController(text: EasemobConfig.defaultPassword);
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final TextEditingController _nicknameController = TextEditingController();

  // false=登录模式，true=注册模式
  bool _isRegisterMode = false;
  // 密码框显隐开关
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  // 登录模式「保持登录状态」勾选框
  bool _keepLoggedIn = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _userController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  /// 切换登录 / 注册分段
  void _switchMode(bool registerMode) {
    if (_isRegisterMode == registerMode) return;
    setState(() {
      _isRegisterMode = registerMode;
      _error = null;
    });
  }

  /// 提交登录或一键「注册并登录」闭环
  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final username = _userController.text.trim().toLowerCase();
    final password = _passwordController.text;

    if (username.isEmpty) {
      setState(() => _error = '请输入用户名');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = '密码长度至少 6 位');
      return;
    }
    if (_isRegisterMode) {
      final confirmPwd = _confirmPasswordController.text;
      if (confirmPwd != password) {
        setState(() => _error = '两次输入的密码不一致');
        return;
      }
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final DemoUserProfile profile;
      if (_isRegisterMode) {
        profile = await AppServerService.instance.registerAndLogin(
          username: username,
          password: password,
          nickname: _nicknameController.text.trim(),
        );
      } else {
        profile = await AppServerService.instance.login(username, password);
      }

      // 将登录用户资料写入 emkit 数据层缓存
      EmKit.instance.dataLayer.upsertUsers([
        User(
          userId: profile.userId,
          nickname: profile.nickname,
          avatarUrl: profile.avatarUrl.isNotEmpty ? profile.avatarUrl : null,
        ),
      ]);

      // 登录环信 5.x SDK
      await EmKit.instance.login(profile.userId);
      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => EmKitHost(
            navigatorKey: appNavigatorKey,
            profilePage: DemoProfilePage(
              initialProfile: profile,
              onLoggedOut: _navigateBackToLogin,
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '${_isRegisterMode ? '注册并登录失败' : '登录失败'}：$e';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  /// 退出登录后重置路由栈回到登录页
  void _navigateBackToLogin() {
    appNavigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const DemoLoginPage()),
      (_) => false,
    );
  }

  /// 构建统一圆角输入框装饰
  InputDecoration _inputDecoration({
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: EmColors.muted, fontSize: 14),
      prefixIcon: Icon(prefixIcon, size: 19, color: EmColors.muted),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: EmColors.soft,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: EmColors.brand, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: EmColors.background,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              // 滑动收起键盘并收紧上下内边距，避免小屏设备（如 iPhone 13 mini）键盘弹出遮挡登录按钮
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // 翡翠绿圆角品牌标「环」
                    Container(
                      key: const Key('demo_brand_logo'),
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: EmColors.brand,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: EmColors.brand.withValues(alpha: 0.24),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        '环',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      '环信 IM',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: EmColors.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isRegisterMode ? '创建新账号并立即体验即时通讯' : '欢迎回来，请登录您的账号',
                      style: const TextStyle(
                        fontSize: 13,
                        color: EmColors.muted,
                      ),
                    ),
                    const SizedBox(height: 24),
                    // 纯白圆角主表单卡片
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: EmColors.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: EmColors.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 「登录 | 注册」分段切换
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: EmColors.soft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _SegmentTab(
                                    key: const Key('demo_tab_login'),
                                    label: '登录',
                                    selected: !_isRegisterMode,
                                    onTap: () => _switchMode(false),
                                  ),
                                ),
                                Expanded(
                                  child: _SegmentTab(
                                    key: const Key('demo_tab_register'),
                                    label: '注册',
                                    selected: _isRegisterMode,
                                    onTap: () => _switchMode(true),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          // 用户名输入框
                          TextField(
                            key: const Key('demo_user_field'),
                            controller: _userController,
                            textInputAction: TextInputAction.next,
                            style: const TextStyle(
                              fontSize: 15,
                              color: EmColors.ink,
                            ),
                            decoration: _inputDecoration(
                              hintText: '用户名（小写字母、数字、_ - .）',
                              prefixIcon: Icons.person_outline,
                            ),
                          ),
                          const SizedBox(height: 12),
                          // 密码输入框（带显隐眼睛图标）
                          TextField(
                            key: const Key('demo_password_field'),
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            textInputAction: _isRegisterMode
                                ? TextInputAction.next
                                : TextInputAction.done,
                            onSubmitted: (_) {
                              if (!_isRegisterMode) unawaited(_submit());
                            },
                            style: const TextStyle(
                              fontSize: 15,
                              color: EmColors.ink,
                            ),
                            decoration: _inputDecoration(
                              hintText: '密码（至少 6 位）',
                              prefixIcon: Icons.lock_outline,
                              suffixIcon: IconButton(
                                key: const Key('demo_password_visibility_btn'),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 19,
                                  color: EmColors.muted,
                                ),
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                              ),
                            ),
                          ),
                          // 注册模式：确认密码 + 选填昵称
                          if (_isRegisterMode) ...[
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('demo_confirm_password_field'),
                              controller: _confirmPasswordController,
                              obscureText: _obscureConfirmPassword,
                              textInputAction: TextInputAction.next,
                              style: const TextStyle(
                                fontSize: 15,
                                color: EmColors.ink,
                              ),
                              decoration: _inputDecoration(
                                hintText: '确认密码',
                                prefixIcon: Icons.lock_reset_outlined,
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscureConfirmPassword
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    size: 19,
                                    color: EmColors.muted,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscureConfirmPassword =
                                        !_obscureConfirmPassword,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('demo_nickname_field'),
                              controller: _nicknameController,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => unawaited(_submit()),
                              style: const TextStyle(
                                fontSize: 15,
                                color: EmColors.ink,
                              ),
                              decoration: _inputDecoration(
                                hintText: '昵称（选填）',
                                prefixIcon: Icons.badge_outlined,
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 10),
                            // 登录模式：保持登录状态
                            Row(
                              children: [
                                SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: Checkbox(
                                    key: const Key('demo_keep_login_checkbox'),
                                    value: _keepLoggedIn,
                                    activeColor: EmColors.brand,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    onChanged: (v) => setState(
                                      () => _keepLoggedIn = v ?? true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () => setState(
                                    () => _keepLoggedIn = !_keepLoggedIn,
                                  ),
                                  child: const Text(
                                    '保持登录状态',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: EmColors.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          // 错误提示
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: EmColors.badge.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  color: EmColors.badge,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          // 主操作按钮：登录 / 注册并登录
                          SizedBox(
                            height: 48,
                            child: ElevatedButton(
                              key: const Key('demo_login_btn'),
                              onPressed: _loading ? null : _submit,
                              child: _loading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      _isRegisterMode ? '注册并登录' : '登录',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'AppKey: ${EasemobConfig.appKey}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: EmColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 分段切换按钮子项
class _SegmentTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? EmColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? EmColors.brand : EmColors.muted,
          ),
        ),
      ),
    );
  }
}

/// Demo「我的」Tab 页面：对接 `GET /api/me` 与 `PATCH /api/me`，支持编辑昵称/个人签名与二次确认退出登录。
class DemoProfilePage extends StatefulWidget {
  final DemoUserProfile initialProfile;
  final VoidCallback onLoggedOut;

  const DemoProfilePage({
    super.key,
    required this.initialProfile,
    required this.onLoggedOut,
  });

  @override
  State<DemoProfilePage> createState() => _DemoProfilePageState();
}

class _DemoProfilePageState extends State<DemoProfilePage> {
  late DemoUserProfile _profile;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _profile = widget.initialProfile;
    unawaited(_refreshMe());
  }

  /// 从 AppServer `GET /api/me` 拉取最新个人资料
  Future<void> _refreshMe() async {
    try {
      final latest = await AppServerService.instance.fetchMe();
      if (!mounted) return;
      setState(() => _profile = latest);
      EmKit.instance.dataLayer.upsertUsers([
        User(
          userId: latest.userId,
          nickname: latest.nickname,
          avatarUrl: latest.avatarUrl.isNotEmpty ? latest.avatarUrl : null,
        ),
      ]);
    } catch (_) {
      // 网络暂不可用时保持现有缓存展示
    }
  }

  /// 弹窗编辑昵称或个人签名并提交 `PATCH /api/me`
  Future<void> _editField({
    required String title,
    required String initialValue,
    required String hintText,
    required bool isNickname,
  }) async {
    var draft = initialValue;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          key: Key(isNickname ? 'demo_edit_nickname_field' : 'demo_edit_signature_field'),
          initialValue: initialValue,
          onChanged: (v) => draft = v,
          maxLines: isNickname ? 1 : 3,
          decoration: InputDecoration(
            hintText: hintText,
            filled: true,
            fillColor: EmColors.soft,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消', style: TextStyle(color: EmColors.muted)),
          ),
          TextButton(
            key: const Key('demo_edit_profile_save_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              '保存',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final value = draft.trim();
    if (isNickname && value.isEmpty) {
      EmKit.instance.emitFeedback('error', '昵称不能为空');
      return;
    }

    setState(() => _saving = true);
    try {
      final updated = isNickname
          ? await AppServerService.instance.updateMe(nickname: value)
          : await AppServerService.instance.updateMe(signature: value);
      if (!mounted) return;
      setState(() => _profile = updated);
      EmKit.instance.dataLayer.upsertUsers([
        User(
          userId: updated.userId,
          nickname: updated.nickname,
          avatarUrl: updated.avatarUrl.isNotEmpty ? updated.avatarUrl : null,
        ),
      ]);
      EmKit.instance.emitFeedback('info', '$title成功');
    } catch (e) {
      EmKit.instance.emitFeedback('error', '$title失败：$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 二次确认退出登录
  Future<void> _confirmLogout() async {
    final confirmed = await showEmConfirmDialog(
      context,
      title: '退出登录',
      message: '确定要退出当前账号「${_profile.nickname}」吗？',
      confirmText: '退出登录',
      destructive: true,
    );
    if (!confirmed) return;

    try {
      await EmKit.instance.logout();
    } catch (_) {}
    AppServerService.instance.logout();
    if (mounted) {
      widget.onLoggedOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final signatureText = _profile.signature.trim().isNotEmpty
        ? _profile.signature.trim()
        : '这个人很懒，还没有填写个性签名';

    return Scaffold(
      backgroundColor: EmColors.background,
      appBar: AppBar(
        title: const Text('我的'),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: EmColors.brand,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: EmColors.brand,
        onRefresh: _refreshMe,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 顶部个人信息卡片
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: EmColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: EmColors.line),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EmAvatar(
                    name: _profile.nickname,
                    seed: _profile.userId,
                    avatarUrl: _profile.avatarUrl,
                    size: 62,
                    borderRadius: 16,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _profile.nickname,
                          key: const Key('demo_me_nickname'),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                            color: EmColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'ID: ${_profile.userId}',
                          key: const Key('demo_me_userid'),
                          style: const TextStyle(
                            fontSize: 13,
                            color: EmColors.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          signatureText,
                          key: const Key('demo_me_signature'),
                          style: const TextStyle(
                            fontSize: 13,
                            color: EmColors.muted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // 编辑昵称与个人签名入口卡片
            Container(
              decoration: BoxDecoration(
                color: EmColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: EmColors.line),
              ),
              child: Column(
                children: [
                  ListTile(
                    key: const Key('demo_edit_nickname_tile'),
                    leading: const Icon(
                      Icons.badge_outlined,
                      color: EmColors.brand,
                    ),
                    title: const Text(
                      '编辑昵称',
                      style: TextStyle(
                        color: EmColors.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      _profile.nickname,
                      style: const TextStyle(
                        fontSize: 12,
                        color: EmColors.muted,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: EmColors.muted,
                    ),
                    onTap: () => _editField(
                      title: '编辑昵称',
                      initialValue: _profile.nickname,
                      hintText: '输入新昵称',
                      isNickname: true,
                    ),
                  ),
                  const Divider(height: 1, indent: 56, color: EmColors.line),
                  ListTile(
                    key: const Key('demo_edit_signature_tile'),
                    leading: const Icon(
                      Icons.edit_note_rounded,
                      color: EmColors.indigo,
                    ),
                    title: const Text(
                      '个人签名',
                      style: TextStyle(
                        color: EmColors.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      signatureText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: EmColors.muted,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: EmColors.muted,
                    ),
                    onTap: () => _editField(
                      title: '编辑个人签名',
                      initialValue: _profile.signature,
                      hintText: '介绍一下你自己',
                      isNickname: false,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            // 退出登录按钮（带二次确认弹窗）
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('demo_logout_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: EmColors.badge,
                  backgroundColor: EmColors.surface,
                  side: const BorderSide(color: EmColors.line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.logout_rounded, size: 19),
                label: const Text(
                  '退出登录',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                onPressed: _confirmLogout,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 宿主层消息举报提交回调签名（便于单元测试注入桩函数，默认走 AppServerService.instance.reportMessage）。
typedef DemoReportMessageHandler = Future<Map<String, dynamic>> Function({
  required String messageId,
  required String tag,
  String? reason,
  String? conversationId,
  String? conversationType,
});

/// 接管 `Ops.messageReport`，将消息举报真实提交至 server-demo `POST /api/messages/report`。
/// 环信 5.x 客户端 SDK 已不再支持消息举报，由宿主（demo 层）承接并与业务 AppServer 交互。
void configureDemoMessageReport(
  EmKit kit, {
  DemoReportMessageHandler? reportHandler,
}) {
  // 默认使用 AppServerService.instance.reportMessage 发起鉴权 POST 请求
  final submitter = reportHandler ?? AppServerService.instance.reportMessage;
  kit.override(Ops.messageReport, (MessageReportInput input) async {
    // 从数据层查找被举报消息，自动补充会话 ID 与会话类型
    final msg = kit.dataLayer.findMessage(input.messageId);
    await submitter(
      messageId: input.messageId,
      tag: input.tag,
      reason: input.reason,
      conversationId: msg?.conversationId,
      conversationType: msg?.conversationType.name,
    );
    // 提交成功后派发反馈事件，由宿主统一提示
    kit.emitFeedback('info', '举报已提交，感谢反馈');
  });
}

/// 生成指向本地 server-demo `/api/mock-map` 的静态地图 PNG 地址。
String buildDemoMockMapUrl(Location loc, {String? baseUrl}) {
  final effectiveBase = baseUrl ?? EasemobConfig.serverDemoBaseUrl;
  final encodedName = Uri.encodeComponent(loc.name ?? '位置');
  return '$effectiveBase/api/mock-map?lat=${loc.latitude}&lng=${loc.longitude}&name=$encodedName';
}

/// 为位置消息复制并补齐 `ext['thumbnailUrl']` 字段。
Message _ensureLocationThumbnailExt(Message message, {String? baseUrl}) {
  if (message.type != MessageType.location || message.location == null) {
    return message;
  }
  final existingThumb = message.ext['thumbnailUrl'];
  if (existingThumb != null && existingThumb.isNotEmpty) {
    return message;
  }
  final nextExt = Map<String, String>.from(message.ext)
    ..['thumbnailUrl'] = buildDemoMockMapUrl(
      message.location!,
      baseUrl: baseUrl,
    );
  return Message(
    messageId: message.messageId,
    localId: message.localId,
    conversationId: message.conversationId,
    conversationType: message.conversationType,
    from: message.from,
    to: message.to,
    type: message.type,
    text: message.text,
    attachment: message.attachment,
    location: message.location,
    card: message.card,
    timestamp: message.timestamp,
    localTimestamp: message.localTimestamp,
    status: message.status,
    direction: message.direction,
    ext: Map<String, String>.unmodifiable(nextExt),
  );
}

/// 注册 Demo 位置地图卡片扩展点（beforeSend / afterReceive + 自定义地图卡片渲染器 + location.view 弹窗）。
void configureDemoLocationCard(EmKit kit, {String? mapBaseUrl}) {
  // 发送前自动写入 ext['thumbnailUrl']，确保对端可直接渲染地图缩略图
  kit.addBeforeSendMiddleware((message) async {
    return _ensureLocationThumbnailExt(message, baseUrl: mapBaseUrl);
  });

  // 接收后兜底补齐 ext['thumbnailUrl']，兼容未携带缩略图的对端位置消息
  kit.addAfterReceiveMiddleware((message) async {
    return _ensureLocationThumbnailExt(message, baseUrl: mapBaseUrl);
  });

  // 注册微信风格位置地图卡片渲染器（发送方与接收方统一展示）
  kit.registerMessageRenderer(MessageTypeIds.location, (context, message) {
    final loc = message.location;
    if (loc == null) {
      return const SizedBox.shrink();
    }
    final thumb = (message.ext['thumbnailUrl']?.isNotEmpty ?? false)
        ? message.ext['thumbnailUrl']!
        : buildDemoMockMapUrl(loc, baseUrl: mapBaseUrl);
    return DemoLocationBubble(
      messageId: message.messageId,
      title: (loc.name?.isNotEmpty ?? false) ? loc.name! : '示例位置',
      address: (loc.address?.isNotEmpty ?? false)
          ? loc.address!
          : '${loc.latitude.toStringAsFixed(4)}, ${loc.longitude.toStringAsFixed(4)}',
      thumbnailUrl: thumb,
      onTap: () {
        unawaited(
          kit.run(
            Ops.locationView,
            LocationViewInput(location: loc, messageId: message.messageId),
          ),
        );
      },
    );
  });

  // 覆盖 Ops.locationView 展示位置详情弹窗
  kit.override(Ops.locationView, (LocationViewInput input) async {
    final ctx = appNavigatorKey.currentContext;
    if (ctx == null) return;
    final loc = input.location;
    await showDialog<void>(
      context: ctx,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('位置详情'),
        content: Text(
          '${loc.name ?? '位置'}\n'
          '${loc.address ?? ''}\n'
          '(${loc.latitude.toStringAsFixed(4)}, ${loc.longitude.toStringAsFixed(4)})',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  });
}

/// 微信风格位置消息地图卡片：上方名称与地址，下方展示 ext['thumbnailUrl'] 地图 PNG 预览。
class DemoLocationBubble extends StatelessWidget {
  /// 消息 ID（用于测试 Key 定位）
  final String messageId;

  /// 位置主标题
  final String title;

  /// 位置详细地址或经纬度文本
  final String address;

  /// 地图缩略图 URL（指向 server-demo `/api/mock-map`）
  final String thumbnailUrl;

  /// 点击卡片回调
  final VoidCallback? onTap;

  const DemoLocationBubble({
    super.key,
    required this.messageId,
    required this.title,
    required this.address,
    required this.thumbnailUrl,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('demo_location_bubble_$messageId'),
      onTap: onTap,
      child: Container(
        width: 230,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: EmColors.line, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 上方：位置名称与详细地址
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: EmColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: EmColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            // 下方：110px 静态地图 PNG 预览
            SizedBox(
              width: double.infinity,
              height: 110,
              child: Image.network(
                thumbnailUrl,
                key: Key('demo_location_map_img_$messageId'),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: EmColors.soft,
                  alignment: Alignment.center,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        color: EmColors.brand,
                        size: 20,
                      ),
                      SizedBox(width: 4),
                      Text(
                        '地图预览',
                        style: TextStyle(fontSize: 12, color: EmColors.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
