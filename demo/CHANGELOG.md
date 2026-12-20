# 更新日志（CHANGELOG）

## 0.2.3 - 2026-12-20

- **修改人**：Flutter 端精细打磨工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.2.3+5`（由 `0.2.2+4` 升级）
- **修改内容**：
  1. **同步升级依赖 `emkit` 至 `0.2.3`**：自动接入统一底部输入栏 `24px` 图标与多行底对齐、文件卡片收发方文案区分，以及图片/视频/文件/语音全附件上传与下载双进度实时展示。
  2. **测试验证**：`flutter analyze` 0 issues，`flutter test` 3/3 全通过。

## 0.2.2 - 2026-12-20

- **修改人**：Flutter 端富媒体气泡同步工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.2.2+4`（由 `0.2.1+3` 升级）
- **修改内容**：
  1. **同步升级 `emkit` 至 `0.2.2`**：接入居中时间分组条以及微信风视频三态气泡、文件卡片、纯净圆角图片与声波律动语音条。
  2. **位置地图卡片扩展点示范（`lib/main.dart`）**：
     - 新增 `configureDemoLocationCard`，通过 `addBeforeSendMiddleware` 与 `addAfterReceiveMiddleware` 为 `location` 消息自动写入/补齐 `ext['thumbnailUrl']`（指向 `${EasemobConfig.serverDemoBaseUrl}/api/mock-map?...`，iOS/桌面为 `http://127.0.0.1:3000/api/mock-map?...`）。
     - 通过 `registerMessageRenderer(MessageTypeIds.location, ...)` 注册微信风位置地图卡片 `DemoLocationBubble`（上方名称+地址，下方 110px 静态地图 PNG 预览），并覆盖 `Ops.locationView` 展示位置详情弹窗。
  3. **测试与构建验证**：补充位置地图卡片中间件与渲染器 Widget 测试，`flutter analyze` 0 issues，`flutter test` 3/3 全通过，`flutter build ios --simulator --no-codesign` 构建通过。

## 0.2.1 - 2026-12-20

- **修改人**：Flutter 端测试与研发（Antigravity）
- **修改版本**：`0.2.1+3`（由 `0.2.0+2` 升级）
- **修改内容**：
  1. **修复小屏设备登录页键盘遮挡与 SnackBar 遮挡底部输入栏**：
     - `DemoLoginPage` 滚动容器新增 `ScrollViewKeyboardDismissBehavior.onDrag` 并优化上下内边距，改善 iPhone 13 mini 等小屏设备弹出键盘后的按钮可达性。
     - 统一宿主 `SnackBar` 为悬浮式（`SnackBarBehavior.floating`，持续 2 秒并在新提示弹出前清理旧提示），避免遮挡聊天页底部输入框与 `+` 按钮；补充监听 `EventNames.featureCustom` 给出中文提示，避免未接入原生选择器时点击无反馈。
  2. **新增全量真实模拟器端到端集成测试（`integration_test/full_e2e_test.dart`）**：
     - 接入 `integration_test`，覆盖登录/注册分段切换、密码显隐、真实登录 `e2e_web_a`、底部三 Tab 切换、通讯录真模糊搜索 `e2e_web`、单聊 `+` 4×2 面板逐项点击、7 类消息与真实附件（`image.jpg`、`voice.mp3`、`video.mp4`、`README.md`、位置、名片、文本）真实上传发送、长按消息菜单、建群→群发→解散、我的页修改个人签名与退出登录二次确认弹窗。
  3. **测试与构建验证**：通过 `flutter analyze`、`flutter test`、iOS 模拟器 `integration_test/full_e2e_test.dart` 全量 PASS 与 `flutter build ios --simulator --no-codesign`。

## 0.2.0 - 2026-12-20

- **修改人**：Flutter 端研发（Antigravity）
- **修改版本**：`0.2.0+2`（由 `0.1.0+1` 升级）
- **修改内容**：
  1. **对齐翡翠绿主题与标准登录/注册页（`01` & `01b`）**：
     - 应用 `EmTheme.lightTheme()` 翡翠绿视觉体系，重构 `DemoLoginPage`：翡翠绿品牌标「环」、「登录 | 注册」分段切换、用户名与密码（带显隐眼睛图标）、保持登录状态复选框、注册模式确认密码与选填昵称，以及「注册并登录」一键闭环（依次对接 `/api/register`、`/api/login` 与可选 `PATCH /api/me`）。
  2. **接入三 Tab「我的」个人资料页（`DemoProfilePage`）**：
     - 展示圆角彩色头像、昵称、用户 ID 与个人签名，支持下拉刷新（`GET /api/me`）、弹窗编辑昵称与个人签名（`PATCH /api/me`）并同步更新 `emkit` 数据层缓存，以及带二次确认弹窗的退出登录。
  3. **接入真模糊搜索加好友**：
     - 在 `main.dart` 中覆盖 `Ops.contactSearchUser`，对接 `server-demo` `GET /api/users/search` 实现真实已注册用户模糊搜索。
  4. **测试与构建验证**：更新 Widget 测试，通过 `flutter analyze`、`flutter test` 与 `flutter build ios --simulator --no-codesign`。

## 0.1.0 - 2026-12-20

- **修改人**：Flutter 端研发（Antigravity）
- **修改版本**：`0.1.0+1`
- **修改内容**：
  1. 通过本地路径依赖 `../easemob-uikit-flutter5.x/emkit`，接入 `emkit` 0.1.0 一期正式版。
  2. 新增 `AppServerService` 对接本地 `server-demo`（`/api/login`），通过 `EmKitConfig.tokenProvider` 向 `emkit` 提供 Token。
  3. 改造 `main.dart`：宿主初始化 `im_flutter_sdk` 5.1.0 后注入 `EmKit.instance.setup`，监听 `feature.unavailable`（提示“下期见”）与 `feedback` 事件，登录后进入 `EmKitHost` 主界面。
  4. 补充 iOS 工程配置（iOS 15+ 与本地 HTTP ATS 支持）和基础 Widget 测试，通过 `flutter analyze`、`flutter test` 与 `flutter build ios --simulator --no-codesign`。
