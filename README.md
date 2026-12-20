# 环信 UIKit 5.x Flutter 组件库（`emkit`）

> 基于环信官方 **Flutter 5.x SDK（`im_flutter_sdk ^5.1.0`）** 从头自研的即时通讯 UI 组件库，面向 Flutter 3+ / Dart 开发者，提供开箱即用的会话列表、单聊、群聊、通讯录、好友申请及七类常用消息能力，同时开放五档 UI 定制、四档行为介入与插件化扩展架构。

- **当前版本**：`0.3.0`（语义化版本管理，与环信 SDK 的 `5.x` 版本独立）
- **Flutter Package 名称**：
  - 核心组件库：`emkit`（位于 `emkit/` 目录）
  - 二期独立插件包：`emkit_reaction`（`plugin.reaction`）、`emkit_thread`（`plugin.thread`）、`emkit_translate`（`plugin.translate`）
- **核心设计主色**：翡翠绿 `#0E8A78`（浅灰绿背景 `#F2F5F4`、纯白卡片 `#FFFFFF`）

---

## 一、分层边界与架构约定

`emkit` 严格遵守单向依赖与职责分离边界，避免将业务账号逻辑耦合进组件库：

```text
im_flutter_sdk (5.x)  ──▶  emkit (UIKit)  ──▶  宿主 App / Demo
```

| 层级 | 职责说明 |
| :--- | :--- |
| **环信 SDK 层（`im_flutter_sdk`）** | 负责长连接、消息收发、本地数据库存储与底层协议；由宿主自行初始化（AppKey、推送、日志、`dataSyncType` 等参数均由宿主直传 SDK，kit 不做中转）。 |
| **UIKit 层（`emkit`）** | 只与环信 SDK 打交道，维护统一内存数据层 `EmDataLayer`、命名操作 `Op`、流程引擎 `EmFlow`、意图路由 `IntentsRegistry`、事件总线 `EmEventBus` 及 Flutter 页面组件。**不依赖任何业务服务端，不直接发起 HTTP 请求，不直接弹出 Toast。** |
| **宿主 App 层** | 负责业务登录/注册、向 AppServer 换取并续期 Token（通过 `tokenProvider` 回调提供给 kit）、批量提供用户昵称与头像（通过 `userProvider` 或 `dataLayer.upsertUsers` 写入），以及监听 `EmKit.instance.events` 统一展示 Toast/提示。 |

---

## 二、一期核心能力清单

- **开箱即用三 Tab 主框架（`EmKitHost`）**：集成「消息」「通讯录」「我的」三 Tab 底部导航，自动聚合总未读红点与待处理好友申请红点，支持传入宿主自定义 `profilePage`。
- **会话列表（`EmConversationListPage`）**：支持顶部本地搜索、确定性四色圆角头像（`EmAvatar`）、置顶浅绿高亮、免打扰灰色角标、未读数（`99+` 上限）、长按与侧滑操作菜单、删除会话二次确认。
- **单聊与群聊（`EmChatPage`）**：
  - 居中时间分组条（今天 `HH:mm` / 昨天 / 7 天内星期 / 更早 `M月d日`），间隔超过 5 分钟自动分组。
  - **七类常用消息完整支持**：文字、图片、语音、视频、文件、位置、个人名片。
  - **微信风富媒体气泡与上传/下载双进度**：
    - 图片（`EmImageBubble`）：纯净圆角自适应宽高比，支持发送上传进度与下载进度遮罩。
    - 视频（`EmVideoBubble`）：封面图 + 底部渐变遮罩 + `M:SS` 时长 + 中央三态浮层（播放 / 下载 / 环形进度）。
    - 文件（`EmFileBubble`）：按扩展名着色文档图标，区分发送方（「上传中 xx% / 已上传」）与接收方（「点击下载 / 下载中 xx% / 已下载」）文案与线性进度条。
    - 语音（`EmVoiceBubble`）：按时长弹性宽度 + `CustomPainter` 三道声波律动动画。
  - 底部输入栏支持按住说话语音切换、多行输入底对齐、快捷表情面板、4×2 分页加号面板（`EmComposerPlusGrid`）；后续期能力（转发、多选、表情回应、翻译、置顶、编辑、举报、话题、音视频通话等）保留入口并派发 `EventNames.featureUnavailable` 事件。
- **通讯录与好友申请（`EmContactListPage`、`EmAddContactPage`、`EmContactRequestListPage`）**：
  - **纯 Dart 零第三方依赖 3834 汉字拼音首字母引擎（`contact_index_helper.dart`）**：覆盖全部 3755 个 GB2312 一级汉字及常见二级姓氏与高频人名用字，内置多音姓氏优先修正，优先按 `nickname` 排序分组（无昵称回退 `userId`），数字/符号/Emoji 归 `#`。
  - 右侧竖排 `A–Z #` 字母索引条支持点击与连续侧滑快速定位，当前命中字母以翡翠绿 `#0E8A78` 圆底高亮，滑动时屏幕中央弹出半透明字母气泡。
  - 支持「新的朋友」申请列表（含验证附言与同意/拒绝操作）、用户搜索加好友（`Ops.contactSearchUser` 可覆盖对接业务模糊搜索）。
- **群组管理（`EmGroupListPage`、`EmCreateGroupPage`、`EmGroupDetailPage`、`EmGroupMemberListPage`）**：支持多选好友建群、查看/修改群信息、成员列表、邀请/移除成员、设置管理员、转让群主、退出群聊与解散群聊（危险操作统一二次确认）。
- **二期内置扩展插件（默认加载，支持宿主通过 `replaces` 替换）**：
  - **引用回复（`builtin.quote`）**：长按引用、输入框上方引用预览条、`beforeSend` 写入 `ext['msgQuote']`、气泡顶引用块点击跳转高亮原消息。
  - **消息编辑（`builtin.edit`）**：己方文本消息编辑弹窗与气泡下方「已编辑」标注。
  - **消息置顶（`builtin.pin`）**：长按置顶/取消置顶、聊天页顶部 `chat.banner` 置顶横幅与置顶消息列表页（`EmPinnedMessagesPage`）。
  - **消息转发与多选（`builtin.forward`）**：单条转发、多选复选框与底部工具栏（逐条转发/合并转发/批量删除）、合并转发卡片（`EmCombineBubble`）、聊天记录详情页（`EmCombineDetailPage`）与转发目标选择页（`EmForwardTargetPage`）。
  - **消息举报（`builtin.report`）**：举报原因分类页（`EmReportMessagePage`）与 `Ops.messageReport`。
- **二期独立插件 Package（按需引入，显式注入 `EmKitConfig.plugins`）**：
  - **`emkit_reaction`（`plugin.reaction`）**：快捷表情栏、气泡下方回应胶囊（计数/翡翠绿高亮/点击切换）与回应成员详情弹窗。
  - **`emkit_thread`（`plugin.thread`）**：群消息话题入口条、群详情「群话题」入口、群话题列表页（`EmThreadListPage`）与话题聊天页（`EmThreadChatPage`）。
  - **`emkit_translate`（`plugin.translate`）**：默认走环信 SDK 翻译（未开通时优雅提示），支持 `translateProvider` 自定义接管与 `fallbackProvider` 演示回退，气泡下方渲染译文卡片（含收起按钮）。

---

## 三、界面样式实拍展示

以下截图均为真实设备运行实拍（翡翠绿设计体系，一期完整页面）：

| 01 登录 / 注册页（Demo 宿主） | 02 搜索添加好友 | 03 通讯录（A–Z 侧滑索引） |
| :---: | :---: | :---: |
| <img src="./docs/images/01_login.png" width="220" alt="登录与注册页" /> | <img src="./docs/images/02_add_contact.png" width="220" alt="搜索添加好友" /> | <img src="./docs/images/03_contacts.png" width="220" alt="通讯录 A-Z 侧滑索引" /> |
| 宿主侧登录/注册分段表单，登录后写入用户资料并调用 `EmKit.instance.login`。 | 支持按用户 ID 或业务模糊搜索（覆盖 `Ops.contactSearchUser`）并填写验证附言发起好友申请。 | 纯 Dart 3834 汉字拼音分组与右侧 `A–Z #` 侧滑索引条，顶部集成「新的朋友」与「我的群聊」入口。 |

| 04 我的群聊列表 | 05 会话列表 | 06 聊天页（单聊 / 群聊） |
| :---: | :---: | :---: |
| <img src="./docs/images/04_groups.png" width="220" alt="我的群聊列表" /> | <img src="./docs/images/05_conversations.png" width="220" alt="会话列表" /> | <img src="./docs/images/06_chat.png" width="220" alt="聊天页" /> |
| 展示已加入的群组列表，点击进入群聊或发起新建群聊。 | 置顶浅绿高亮、确定性彩色头像、时间格式化、未读红点与长按/侧滑操作菜单。 | 居中时间分组条、翡翠绿/纯白气泡、多行底对齐输入栏与长按消息菜单。 |

| 07 群详情与成员管理 | 08 聊天页 4×2 加号面板 | 09 微信风富媒体与位置卡片 |
| :---: | :---: | :---: |
| <img src="./docs/images/07_group_detail.png" width="220" alt="群详情页" /> | <img src="./docs/images/08_chat_plus.png" width="220" alt="4x2 加号面板" /> | <img src="./docs/images/09_rich_messages.png" width="220" alt="富媒体消息气泡" /> |
| 展示群成员网格、群名称/公告、邀请与移出成员、退群/解散群聊二次确认。 | 4×2 分页网格，内置相册、拍摄、视频、文件、位置、名片及后续期扩展入口。 | 图片、视频三态、文件收发双进度、声波语音条、名片与自定义静态地图位置卡片。 |

| 10 [二期] 高阶消息综合态 | 11 [二期] 多选与批量转发 | 12 [二期] 合并转发详情页 |
| :---: | :---: | :---: |
| <img src="./docs/images/10_phase2_chat.png" width="220" alt="二期高阶消息综合态" /> | <img src="./docs/images/11_phase2_multiselect.png" width="220" alt="二期多选模式" /> | <img src="./docs/images/12_phase2_combine_detail.png" width="220" alt="二期合并转发详情页" /> |
| 置顶横幅、引用回复、已编辑标注、表情回应胶囊、译文卡片与合并转发卡片。 | 左侧复选框勾选态与底部逐条转发 / 合并转发 / 批量删除工具栏。 | `EmCombineDetailPage` 完整呈现合并聊天记录子消息列表。 |

---

## 四、环境与依赖要求

| 依赖项 | 要求版本 | 说明 |
| :--- | :--- | :--- |
| **Flutter** | Flutter 3+（`>=1.17.0`，建议 `3.24+`） | Material 3 支持 |
| **Dart SDK** | `^3.9.2` | 见 `emkit/pubspec.yaml` |
| **环信 Flutter SDK** | `im_flutter_sdk: ^5.1.0` | 由宿主与 `emkit` 共同依赖的 5.x 底座 |
| **目标平台** | iOS 15+ / Android API 21+ | 遵循环信 5.x 原生 SDK 要求 |

---

## 五、安装与集成方式

`emkit` **不发布到 pub.dev 公共仓库**，支持通过 **Git 仓库 URL** 或 **本地 Path** 直接集成到你的 Flutter 工程。

### 方式一：Git URL 集成（推荐）

在宿主项目的 `pubspec.yaml` 中添加 `im_flutter_sdk` 与 `emkit`：

```yaml
dependencies:
  flutter:
    sdk: flutter
  im_flutter_sdk: ^5.1.0
  emkit:
    git:
      url: https://github.com/Easemob-Community/easemob-uikit-flutter5.x.git
      path: emkit
      ref: 0.2.5 # 或指定分支名，如 feat/phase1-flutter
```

### 方式二：本地 Path 集成（开发联调推荐）

将本仓库克隆到本地后，在宿主项目 `pubspec.yaml` 中使用相对路径引用：

```yaml
dependencies:
  flutter:
    sdk: flutter
  im_flutter_sdk: ^5.1.0
  emkit:
    path: ../easemob-uikit-flutter5.x/emkit
```

执行依赖拉取：

```bash
flutter pub get
```

---

## 六、5 分钟快速上手

下面给出完整的最小可运行接入示例，涵盖：**初始化环信 5.x SDK → 注入 `EmKit.instance.setup` → 注册事件监听 → 登录并进入 `EmKitHost` 或指定 `EmChatPage`**。

> **注意命名冲突**：`emkit` 导出了环信连接状态枚举 `ConnectionState`（与 Flutter `widgets.dart` 中的 `ConnectionState` 同名），导入 `material.dart` 时请加上 `hide ConnectionState`。

```dart
import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:im_flutter_sdk/im_flutter_sdk.dart' as em;

/// 全局导航 Key，供 emkit 的 FlutterNavAdapter 推入步骤页与弹窗
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// 全局 ScaffoldMessenger Key，用于宿主统一展示反馈提示
final GlobalKey<ScaffoldMessengerState> appMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. 宿主负责初始化环信 5.x SDK
  // 提示：如希望登录后自动同步会话、联系人与已加入群组，建议显式配置 dataSyncType
  await em.ChatClient.getInstance.init(
    em.ChatOptions.withAppKey(
      'your_org#your_app',
      dataSyncType: em.ChatDataSyncType.conversations |
          em.ChatDataSyncType.contacts |
          em.ChatDataSyncType.joinedGroups,
    ),
  );
  await em.ChatClient.getInstance.startCallback();

  // 2. 将已初始化的 ChatClient 与集中配置注入 EmKit 单例
  EmKit.instance.setup(
    em.ChatClient.getInstance,
    EmKitConfig(
      // 宿主提供环信用户 Token（登录及 Token 即将过期自动续期时触发）
      tokenProvider: (String userId) async {
        return await fetchTokenFromYourAppServer(userId);
      },
      // 宿主按需批量提供用户昵称与头像（会话列表、通讯录、群成员自动触发拉取）
      userProvider: (List<String> userIds) async {
        return await fetchUsersFromYourAppServer(userIds);
      },
      // 接入宿主 Navigator
      navAdapter: FlutterNavAdapter(navigatorKey: appNavigatorKey),
    ),
  );

  // 3. 宿主统一监听 kit 抛出的事件（kit 内部不直接弹 Toast）
  _bindKitEvents();

  runApp(const MyApp());
}

void _bindKitEvents() {
  void showToast(String text) {
    final messenger = appMessengerKey.currentState;
    messenger?.clearSnackBars();
    messenger?.showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  // 后续期入口被点击时的提示
  EmKit.instance.events.on(EventNames.featureUnavailable, (event) {
    final payload = event.payload as FeatureUnavailablePayload?;
    showToast('「${payload?.feature ?? '该功能'}」暂未开放');
  });

  // kit 通用反馈事件
  EmKit.instance.events.on(EventNames.feedback, (event) {
    final payload = event.payload as FeedbackPayload?;
    if (payload != null) showToast(payload.messageKey);
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '环信 IM',
      navigatorKey: appNavigatorKey,
      scaffoldMessengerKey: appMessengerKey,
      // 直接复用 emkit 内置的翡翠绿 Material 3 浅色主题
      theme: EmTheme.lightTheme(),
      home: const LoginEntryPage(),
    );
  }
}

/// 示例：登录后进入 EmKitHost 三 Tab 首页，或直接跳转到指定聊天页
Future<void> loginAndEnter(BuildContext context, String userId) async {
  // 可选：提前将当前用户资料写入数据层缓存
  EmKit.instance.dataLayer.upsertUsers([
    User(userId: userId, nickname: '林知夏'),
  ]);

  // 通过 kit 登录（内部会调用 tokenProvider 并在切换账号时清空旧用户内存数据）
  await EmKit.instance.login(userId);
  if (!context.mounted) return;

  // 方式 A：进入开箱即用的「消息 / 通讯录 / 我的」三 Tab 首页
  Navigator.of(context).pushReplacement(
    MaterialPageRoute<void>(
      builder: (_) => EmKitHost(
        navigatorKey: appNavigatorKey,
        onLogout: () async {
          await EmKit.instance.logout();
        },
      ),
    ),
  );

  // 方式 B：如果只需在业务页中直达某个单聊或群聊页面
  // Navigator.of(context).push(
  //   MaterialPageRoute<void>(
  //     builder: (_) => const EmChatPage(
  //       conversationId: 'target_user_id',
  //       conversationType: ConversationType.single,
  //       title: '对方昵称',
  //     ),
  //   ),
  // );
}
```

> **绕过 `EmKit.instance.login` 直接用 SDK 登录也能工作**：若宿主已有独立登录流程，直接调用 `ChatClient.getInstance.loginWithToken(...)`，只要此前已完成 `EmKit.instance.setup(...)`，kit 会通过 SDK 连接事件自动同步状态。

---

## 七、导航与页面嵌入说明

`emkit` 不接管宿主路由，只通过 `NavAdapter` 接口（内置实现 `FlutterNavAdapter`）与宿主的 `Navigator` 协同工作：

1. **绑定 `FlutterNavAdapter`**：
   - 推荐在 `EmKitConfig(navAdapter: FlutterNavAdapter(navigatorKey: appNavigatorKey))` 中传入与 `MaterialApp.navigatorKey` 相同的 `GlobalKey<NavigatorState>`。
   - 若使用 `EmKitHost(navigatorKey: appNavigatorKey)` 且此前未显式传入 `navAdapter`，`EmKitHost` 会在 `initState` 中自动调用 `EmKit.instance.attachNavAdapter(...)` 完成绑定。
   - 系统返回键、侧滑返回手势或导航栏返回使 `Navigator.push` 的 `Future` 以 `null` 结束时，`FlutterNavAdapter` 会将其统一识别为 `StepResult.back`。
2. **页面粒度灵活嵌入**：
   - **完整三 Tab 首页**：使用 `EmKitHost`，支持 `initialIndex`、`profilePage`（替换「我的」Tab）、`onLogout`。
   - **单独嵌入会话列表或通讯录**：可将 `EmConversationListPage(showAppBar: false)` 或 `EmContactListPage(showAppBar: false)` 直接嵌入宿主自己的 `TabBarView` / `IndexedStack`，并通过 `onConversationTap` 自定义点击行为。
   - **独立聊天页**：直接推入 `EmChatPage(conversationId: ..., conversationType: ConversationType.single / ConversationType.group, title: ...)`。

---

## 八、事件监听与宿主反馈

`EmKit.instance.events` 是全局统一的广播事件总线（`EmEventBus`），**登出时不会清空宿主注册的监听**，取消订阅只需调用 `on(...)` 返回的清理函数。

### 常用事件速查

| 事件常量（`EventNames`） | 载荷类型 | 典型用途 |
| :--- | :--- | :--- |
| `EventNames.featureUnavailable` | `FeatureUnavailablePayload` | 后续期功能入口（翻译、转发、音视频通话等）被点击时，宿主提示“功能暂未开放” |
| `EventNames.featureCustom` | `FeatureCustomPayload` | 加号面板或内置占位能力（如未覆盖原生媒体/文件选择器）被触发时，由宿主承接 |
| `EventNames.feedback` | `FeedbackPayload` | kit 内部操作提示（复制成功、错误原因等），字段 `kind` / `messageKey` |
| `EventNames.flowCompleted` | `FlowCompletedPayload` | 多步骤流程（删除会话、发送位置/名片、退群等）成功完成 |
| `EventNames.flowCancelled` | `FlowCancelledPayload` | 流程被用户取消或第一步返回终止 |
| `EventNames.flowFailed` | `FlowFailedPayload` | 流程执行异常（含 `errorCode` / `errorMessage`） |
| `EventNames.opStarted` / `opFinished` | `OpStartedPayload` / `OpFinishedPayload` | 观测任意 Op 的开始、结束与错误码（用于埋点或 Loading） |
| `EventNames.connectionChanged` | `ConnectionChangedPayload` | 环信 SDK 连接状态变化（`ConnectionState`） |
| `EventNames.authTokenWillExpire` / `authTokenExpired` | 无载荷 | Token 即将过期（kit 会先尝试调用 `tokenProvider` 自动续期）或已过期 |

### 监听附件上传与下载进度

除了气泡内置的实时进度渲染，宿主也可以通过 `ValueNotifier` 直接订阅附件进度：

```dart
// 监听发送/重发中的附件上传进度（Map<messageIdOrLocalId, 0..100>）
EmKit.instance.attachmentUploadProgress.addListener(() {
  final progressMap = EmKit.instance.attachmentUploadProgress.value;
  debugPrint('上传进度：$progressMap');
});

// 监听接收方附件下载进度（Map<messageId, 0..100>）
EmKit.instance.attachmentDownloadProgress.addListener(() {
  final progressMap = EmKit.instance.attachmentDownloadProgress.value;
  debugPrint('下载进度：$progressMap');
});
```

---

## 九、常见问题排障

1. **登录后通讯录或已加入群组为空？**
   - 检查 `em.ChatOptions.withAppKey(...)` 是否开启了 `dataSyncType`：环信 5.x SDK 支持按位或指定登录自动同步范围，建议传入 `ChatDataSyncType.conversations | ChatDataSyncType.contacts | ChatDataSyncType.joinedGroups`；同时确认已调用 `await em.ChatClient.getInstance.startCallback()`。
2. **会话列表、消息头像或通讯录只显示 `userId` 不显示昵称/头像？**
   - `emkit` 不主动调用业务接口，需在 `EmKitConfig` 中配置 `userProvider` 按 `List<String> userIds` 批量返回 `List<User>`；或在宿主业务请求返回后主动调用 `EmKit.instance.dataLayer.upsertUsers([...])` 写入内存缓存，页面会自动刷新。
3. **编译报错：`ConnectionState` 或 `Intent` 命名冲突？**
   - `emkit` 导出了环信连接状态枚举 `ConnectionState` 与路由意图类 `Intent<P>`，与 Flutter `material.dart` / `widgets.dart` 同名。在引入 `material.dart` 时使用 `import 'package:flutter/material.dart' hide ConnectionState, Intent;` 即可。
4. **点击加号面板「相册 / 拍摄 / 视频 / 文件」或按住说话提示“需由宿主或插件接入原生选择器”？**
   - `emkit` 核心保持零第三方原生插件强绑定，默认内置占位实现并派发 `EventNames.featureCustom`。生产环境只需通过 `EmKit.instance.override(...)` 覆盖 `Ops.mediaPickImage` / `Ops.mediaCapture` / `Ops.mediaPickVideo` / `Ops.filePick` / `Ops.voiceRecord`，对接 `image_picker`、`file_picker` 等原生插件即可，发送逻辑由 kit 自动完成。
5. **调用 `presentForResult` 或触发确认弹窗报错 `NavAdapter 尚未绑定`？**
   - 请确认已在 `EmKitConfig(navAdapter: FlutterNavAdapter(navigatorKey: appNavigatorKey))` 中传入与 `MaterialApp.navigatorKey` 一致的 `GlobalKey<NavigatorState>`。

---

## 十、运行本仓库 Demo 与配套 AppServer

本仓库根目录内置完整可运行的集成示例工程 [`demo/`](./demo/)（依赖本地 `../emkit` 路径，展示完整登录/注册、Token 自动续期、用户资料同步、模糊搜索加好友、群组管理及七类消息端到端体验）。

### 1. 启动配套 AppServer（`server-demo`）

Demo 的账号注册、登录鉴权与环信 IM Token 签发由配套服务端仓库 **[Easemob-Community/server-demo](https://github.com/Easemob-Community/server-demo)** 提供，其核心能力包括：

- **业务账号与登录态**：提供 `/api/register`、`/api/login` 及 JWT `sessionToken` 会话鉴权；
- **环信 IM Token 签发与续期**：服务端安全持有环信 REST `Client ID / Client Secret`，自动创建环信用户并签发/续签 IM Token（`/api/easemob/token`）；
- **用户资料与搜索能力**：提供个人资料查询/修改与用户模糊搜索，供 Demo 覆盖 `userProvider` 与 `Ops.contactSearchUser`；
- **声网 RTC Token 下发**：预留音视频通话扩展所需的 RTC Token 与 UID 映射接口。

**3 步本地启动 `server-demo`：**

```bash
# 1. 克隆配套 AppServer 仓库
git clone https://github.com/Easemob-Community/server-demo.git
cd server-demo

# 2. 复制环境变量模板并填入你的环信 AppKey / Client ID / Client Secret
cp .env.example .env

# 3. 安装依赖并启动服务（默认监听 http://localhost:3000）
npm install && npm run dev
```

### 2. 运行 Flutter Demo

确保 `server-demo` 已在本地 `3000` 端口运行后，在当前仓库根目录执行：

```bash
cd demo && flutter pub get && flutter run
```

> **模拟器访问本地 AppServer 地址说明**（已在 `demo/lib/easemob_config.dart` 中自动适配）：
> - **iOS 模拟器 / 桌面端**：默认请求 `http://127.0.0.1:3000`；
> - **Android 模拟器**：默认请求 `http://10.0.2.2:3000`（Android 模拟器访问宿主机回环地址的映射网关）；
> - **真机联调**：请将 `demo/lib/easemob_config.dart` 中的 `serverDemoBaseUrl` 改为宿主机局域网 IP（如 `http://192.168.x.x:3000`），并确保手机与电脑处于同一局域网。

---

## 十一、文档导航

- **深度自定义与插件开发指南**：[./docs/customization.md](./docs/customization.md)（五档 UI 定制、四档行为介入、消息管道与位置静态地图卡片端到端案例、流程编排与 `EmKitPlugin` 插件开发）
- **内置可运行示例工程**：[./demo/](./demo/)（集成 `emkit` 与 `server-demo` 的完整宿主 Demo）
- **版本变更日志**：[./emkit/CHANGELOG.md](./emkit/CHANGELOG.md)
- **Package 说明**：[./emkit/README.md](./emkit/README.md)
