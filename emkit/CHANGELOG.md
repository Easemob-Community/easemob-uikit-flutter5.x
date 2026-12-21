# 更新日志（CHANGELOG）

## 0.3.2 - 2026-12-21

- **修改人**：Flutter 端研发工程师（Antigravity）
- **修改时间**：2026-12-21
- **修改版本**：`0.3.2`（由 `0.3.1` 升级）
- **修改内容**：
  1. **完善消息气泡/会话列表/通讯录真实头像（`avatarUrl`）与昵称（`nickname`）实时渲染**：
     - `EmDataLayer`（`emkit/lib/src/core/em_data_layer.dart`）：新增 `needsUserProfile` 去重检测（配合 `_inflightUserIds`/`_attemptedUserIds` 防止重复并发拉取），优化 `upsertUsers` 合并更新逻辑并支持 `fallbackFetcher`；
     - `EmKit`（`emkit/lib/src/core/em_kit.dart`）：新增 `ensureUserProfiles(...)`（优先调用宿主 `userProvider`，未配置时自动分批回退环信 5.x SDK `userInfoManager.fetchUserInfoById`），注册 `ChatUserInfoEventHandler`（`onSelfUserInfoUpdate` / `onUserInfoUpdate`），并在登录、拉取会话、拉取联系人、拉取历史消息与收到新消息时自动补齐缺失资料；
     - `EmChatPage`（`emkit/lib/src/ui/em_chat_page.dart`）：订阅 `dataLayer.userStream` 实时刷新单聊标题与己方/对方消息气泡头像及昵称，进入聊天页或消息列表更新时自动收集缺失资料的 `senderId`（含当前登录用户自己）批量拉取资料；
     - `EmConversationListPage`、`EmContactListPage`：优先读取数据层最新用户资料缓存，确保个人资料修改后聊天页、会话列表与通讯录即时同步刷新；
     - `Demo`（`demo/lib/chat_service.dart`、`demo/lib/main.dart`）：`AppServerService` 新增 `fetchUserProfiles` 并注入 `EmKitConfig.userProvider`。
  2. **补充定制化效果实拍图与文档对比（`docs/images/custom/`、`docs/customization.md`）**：
     - 在 iOS Simulator（iPhone 16）采集 4 张定制化效果实拍图：`custom_01_theme_brand.png`（第 1 档深海蓝 `#2563EB` 主题）、`custom_02_plus_actions.png`（第 3 档定制加号面板）、`custom_03_slots.png`（第 5 档顶部横幅与气泡底部业务标签插槽）、`custom_04_custom_renderer.png`（消息管道与收发双方向位置静态地图卡片）；
     - 更新 `docs/customization.md`，在对应章节下方插入默认效果与定制效果的并排对比表格。
  3. **测试验证**：新增 `emkit/test/user_profile_realtime_test.dart`，`emkit`（47/47）与 `demo`（4/4）均通过 `flutter test` 与 `flutter analyze`（0 issues）。

## 0.3.1 - 2026-12-21

- **修改人**：Flutter 端研发工程师（Antigravity）
- **修改时间**：2026-12-21
- **修改版本**：`0.3.1`（由 `0.3.0` 升级）
- **修改内容**：
  1. **明确 Kit 层消息举报分层边界（`emkit/lib/src/core/em_kit.dart`）**：
     - 环信 5.x 客户端 SDK 已明确不再支持消息举报，`Ops.messageReport` 默认实现不调用 SDK、不请求 AppServer，仅派发 `EventNames.feedback` 提示宿主由业务 AppServer 承接并通过 `override(Ops.messageReport)` 接管提交。
  2. **Demo 层对接 `server-demo` 真实消息举报（`demo/lib/chat_service.dart`、`demo/lib/main.dart`）**：
     - `AppServerService` 新增 `reportMessage(...)`，携带 `Bearer <sessionToken>` 调用 `POST /api/messages/report` 持久化举报记录；
     - `main()` 在 `EmKit.instance.setup` 后通过 `configureDemoMessageReport` 覆盖 `Ops.messageReport`，自动从 `dataLayer` 补齐 `conversationId`/`conversationType` 提交至 `server-demo` 并在成功后派发反馈提示。
  3. **测试验证**：在 `emkit/test/phase2_test.dart` 与 `demo/test/widget_test.dart` 补充默认提示与 Demo 覆盖接管测试，`emkit` 与 `demo` 均通过 `flutter analyze && flutter test`。

## 0.3.0 - 2026-12-20

- **修改人**：Flutter 端研发工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.3.0`（由 `0.2.5` 升级，对齐 `catalog v0.2.0` 二期契约）
- **修改内容**：
  1. **核心层与 `im_flutter_sdk 5.1.0` 二期全量适配（`emkit`）**：
     - 同步 `catalog.dart`（`v0.2.0`），支持 `MessageType.combine`（`CombineMessageBody` / `fetchCombineMessageDetail`）与会话列表 `[聊天记录]` 摘要；
     - 扩展 `EmDataLayer`：`ext['msgQuote']` 解析与序列化、编辑态（`isEdited`/`editedAt`）、置顶消息表、表情回应表、群话题概览表、译文缓存以及聊天页多选/引用/高亮交互态；
     - 升级 `SlotIds` 渲染机制支持同一插槽注册多个 Widget 渲染器有序叠加，互不覆盖；`EmPluginApi` 新增 `addBeforeSendMiddleware` 与 `addAfterReceiveMiddleware`；
     - 注册并实现全部二期默认 Op：`message.edit`、`message.pin` / `unpin` / `loadPinned`、`message.forward` / `forwardCombine` / `downloadCombine`、`message.report`（注：`im_flutter_sdk 5.1.0` 暂未提供 `reportMessage` API，核心层预留标准 Op 支持宿主 `override`）、`message.reactionAdd` / `reactionRemove` / `reactionList` / `reactionDetail`、`message.translate`、`thread.create` / `loadList` / `fetchDetail` / `updateName` / `leave` / `destroy`；
     - 补全 SDK 事件监听：`onMessageContentChanged`、`onMessagePinChanged`、`onMessageReactionDidChange` 与 `ChatThreadEventHandler`，幂等刷新 `DataLayer` 并派发对应 `EventNames.*`。
  2. **5 个二期 Kit 内置插件（默认加载，支持宿主通过 `replaces` 替换）**：
     - `builtin.quote`：输入框上方引用预览条、`beforeSend` 写入 `ext['msgQuote']`、气泡顶引用块与点击跳转高亮原消息；
     - `builtin.edit`：己方文本消息编辑弹窗、`Ops.messageEdit` 与气泡下方「已编辑」标注；
     - `builtin.pin`：长按置顶/取消置顶、`chat.banner` 置顶横幅与 `EmPinnedMessagesPage`；
     - `builtin.forward`：单条转发、多选复选框与底部批量工具栏（逐条转发/合并转发/批量删除）、`EmCombineBubble` 合并转发卡片、`EmCombineDetailPage` 与 `EmForwardTargetPage`；
     - `builtin.report`：`EmReportMessagePage` 举报原因选择页与 `Ops.messageReport`。
  3. **3 个独立 Flutter 插件 Package（仓库根目录与 `emkit/` 同级，仅依赖 `emkit`）**：
     - `emkit_reaction`（`plugin.reaction`）：快捷表情栏、气泡下方回应胶囊（计数/高亮/点击切换）与回应成员详情弹窗；
     - `emkit_thread`（`plugin.thread`）：群消息话题入口条、群详情「群话题」入口、`EmThreadListPage` 与 `EmThreadChatPage`；
     - `emkit_translate`（`plugin.translate`）：支持 `translateProvider` 自定义接管与 `fallbackProvider` 演示回退（默认走环信 SDK，未开通时优雅提示），提供气泡下方译文卡片（含收起按钮）。
  4. **Demo 完整接入（`demo/`）**：
     - `demo/pubspec.yaml` 引入 `emkit_reaction`、`emkit_thread`、`emkit_translate` 并在 `demo/lib/main.dart` 显式注入 `plugins: [...]`；
     - 在 `ChatOptions.withAppKey` 中开启 `dataSyncType`（会话 + 联系人 + 已加入群组同步）。
  5. **全量验证**：`emkit`（44/44）、`emkit_reaction`（1/1）、`emkit_thread`（1/1）、`emkit_translate`（2/2）、`demo`（3/3）全部通过 `flutter pub get && flutter analyze && flutter test`（0 issues）。

## 0.2.5 - 2026-12-20

- **修改人**：Flutter 端研发工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.2.5`（由 `0.2.4` 升级）
- **修改内容**：
  1. **仓库内集成完整 Flutter Demo（`demo/`）**：
     - 将独立 `flutter-demo` 工程源码与配置迁移合并至本仓库 `demo/` 目录，剔除 `.git`、`build`、`.dart_tool`、`ios/Pods`、`ios/.symlinks`、`ios/Flutter/ephemeral`、`android/.gradle`、`.env`、`.DS_Store` 等构建产物与敏感文件。
     - 将 `demo/pubspec.yaml` 中的本地 `emkit` 依赖路径调整为 `../emkit`，并在仓库根目录新增 `.gitignore` 统一忽略 `demo/` 与 `emkit/` 构建及平台依赖产物。
  2. **补全 Demo 与配套 AppServer 启动文档（`README.md`）**：
     - 新增「运行本仓库 Demo 与配套 AppServer」章节，给出 `cd demo && flutter pub get && flutter run` 运行方式；
     - 明确关联配套服务端仓库 `https://github.com/Easemob-Community/server-demo`，补充其提供的业务能力、3 步本地启动流程及 iOS 模拟器（`127.0.0.1:3000`）/ Android 模拟器（`10.0.2.2:3000`）地址说明。
  3. **全量验证**：`emkit` 执行 `flutter test`（38/38 全通过）与 `flutter analyze`（0 issues）；`demo` 执行 `flutter pub get`、`flutter analyze`（0 issues）与 `flutter test` 全部通过。

## 0.2.4 - 2026-12-20

- **修改人**：Flutter 端研发工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.2.4`（由 `0.2.3` 升级）
- **修改内容**：
  1. **新增零依赖中文拼音首字母与分组工具（`lib/src/utils/contact_index_helper.dart`、`lib/emkit.dart`）**：
     - 纯 Dart 零第三方依赖，完整覆盖全部 3755 个 GB2312 一级汉字及常见二级姓氏与高频人名用字（共 3834 字），并内置常见多音姓氏优先修正，确保「阿花→A」「陈小明→C」「杜杰→D」「林知夏→L」「苏婉清→S」「王芳→W」「张伟→Z」「赵敏→Z」等 100% 准确；英文取首字母大写 `A`–`Z`，数字/符号/Emoji 归 `#`。
     - 提供 `resolveContactDisplayName`、`getContactInitialLetter`、`getUserIndexLetter` 与 `groupContactsByLetter`，优先按 `nickname` 排序分组，无昵称回退 `userId`。
  2. **升级通讯录页面支持 A–Z/# 分组与侧滑索引（`lib/src/ui/em_contact_pages.dart`）**：
     - 保留顶部搜索栏、「新的朋友」与「我的群聊」入口区，下方好友列表按 `A`–`Z` / `#` 浅灰底色大写字母分组头渲染。
     - 列表右侧叠加竖排 `A–Z #` 字母索引栏，通过 `GestureDetector` 支持点击与 `onVerticalDragStart / onVerticalDragUpdate / onVerticalDragEnd` 连续滑动快速定位 `ScrollController` 到对应分组，当前命中字母以翡翠绿 `#0E8A78` 圆底白字高亮，并与列表滚动联动。
     - 按住/滑动索引条时，屏幕中央弹出半透明圆形大号字母提示气泡，松手自动消失。
  3. **测试验证**：新增 `test/contact_index_test.dart` 覆盖中文/英文/数字 `#` 排序分组单元测试及 `EmContactListPage` 侧滑索引与中央气泡 Widget 测试，`flutter analyze` 0 issues，`flutter test` 38/38 全通过。
  4. **补全中文开发者文档（`README.md`、`emkit/README.md`、`docs/customization.md`）**：
     - 编写完全自包含的仓库中文主文档 `README.md` 与精简同步 `emkit/README.md`，补充 9 张真机/模拟器界面实拍展示、分层边界、一期能力清单、Git/本地安装方式、5 分钟快速上手（含 `ChatOptions.withAppKey` 的 `dataSyncType` 同步提示）、导航嵌入、事件监听与排障指南。
     - 新增深度自定义与插件开发指南 `docs/customization.md`，系统覆盖五档 UI 定制、四档 Op 行为介入、位置静态地图卡片收发双方向中间件与渲染器端到端完整 Dart 案例、意图改绑、流程编排、`presentForResult`、`dataLayer.upsertUsers` 以及 `EmKitPlugin` 插件开发与冲突治理。

## 0.2.3 - 2026-12-20

- **修改人**：Flutter 端精细打磨工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.2.3`（由 `0.2.2` 升级）
- **修改内容**：
  1. **统一底部输入栏图标尺寸与多行底对齐（`em_chat_page.dart`）**：
     - 统一语音、表情、加号三个按钮为 `24px` 图标尺寸与 `40×40` 紧凑热区，输入栏 `Row` 使用 `CrossAxisAlignment.end` 底对齐，多行输入增高时所有按钮与发送按钮稳稳锚定底部。
  2. **文件卡片区分收发方文案（`em_rich_bubbles.dart`）**：
     - 发送方展示「上传中 xx% / 已上传」（上传中带进度条），接收方展示「点击下载 / 下载中 xx% / 已下载」（下载中带进度条），避免发送方误显示“已下载”。
  3. **全附件消息上传与下载双进度（`em_kit.dart`、`em_rich_bubbles.dart`、`builtin_plugins.dart`）**：
     - 在 `EmKit` 新增 `attachmentUploadProgress`（`ValueNotifier<Map<String, int>>`）及 `setAttachmentUploadProgress` / `clearAttachmentUploadProgress`，通过 `ChatMessageEvent.onProgress` 实时追踪附件发送/重发上传进度，并在 `onSuccess`、`onError` 及发送异常/超时后自动移除。
     - 图片（`EmImageBubble`）、视频（`EmVideoBubble`）、文件（`EmFileBubble`）、语音（`EmVoiceBubble`）四个气泡组件统一接入 `attachmentUploadProgress` 与 `attachmentDownloadProgress` 双进度实时渲染。
  4. **测试验证**：在 `test/rich_bubbles_test.dart` 补充输入栏对齐与图标尺寸、文件卡片收发方文案及全附件上传/下载双进度测试，`flutter analyze` 与 `flutter test`（kit + demo）全部通过。

## 0.2.2 - 2026-12-20

- **修改人**：Flutter 端富媒体气泡同步工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.2.2`（由 `0.2.1` 升级）
- **修改内容**：
  1. **居中时间分组条（`em_chat_page.dart`、`em_theme.dart`）**：
     - 新增 `formatEmChatGroupTimestamp` 时间分组格式化工具（支持今天 `HH:mm`、昨天 `昨天 HH:mm`、7 天内 `星期X HH:mm`、更早 `M月d日 HH:mm`）。
     - 在 `EmChatPage` 中实现首条消息及间隔 > 5 分钟自动插入居中时间分组标签，消除每条气泡下的重复时间戳。
  2. **微信风富媒体气泡套件（`em_rich_bubbles.dart`、`builtin_plugins.dart`）**：
     - **视频三态气泡（`EmVideoBubble`）**：圆角封面图 + 底部渐变遮罩 + 右下角 `M:SS` 时长 + 中央 48×48 三态浮层（发送方/本地已存在显示播放按钮，接收方未下载显示下载按钮，点击下载显示环形进度条与百分比，下载完成后自动切换播放态）。
     - **文件卡片（`EmFileBubble`）**：纯白圆角卡片，左侧 2 行文件名 + 格式化文件大小/下载状态 + 下载进度条（`LinearProgressIndicator`），右侧按扩展名着色的 42×48 文档图标（PDF 红、压缩包琥珀、代码/文档翡翠绿、音频蓝灰等）。
     - **纯净圆角图片气泡（`EmImageBubble`）**：无外层多余绿/白框，按原始宽高比自适应展示并带柔和细描边与加载回退。
     - **声波律动语音条（`EmVoiceBubble`、`EmVoiceWavePainter`）**：按时长弹性宽度 + `CustomPainter` 三道声波弧线（发送方朝左、接收方朝右，点击播放时 `Timer` 驱动 1→2→3 逐级律动动画）+ 秒数标签 `3"`。
  3. **附件下载进度与封面回退增强（`em_kit.dart`、`em_data_layer.dart`）**：
     - 在 `EmKit` 新增 `attachmentDownloadProgress`（`ValueNotifier<Map<String, int>>`）与 `downloadAttachmentWithProgress`，接入 `ChatMessageEvent.onProgress` 实时回调并在下载完成后自动刷新内存消息窗口。
     - `sdkMessageToCatalog` 对视频封面在远端缩略图缺失时自动回退至 `thumbnailLocalPath`。
  4. **测试验证**：新增 `test/rich_bubbles_test.dart` 覆盖时间分组与全部 4 类富媒体气泡交互，`flutter analyze` 0 issues，`flutter test` 31/31 全通过。

## 0.2.1 - 2026-12-20

- **修改人**：Flutter 端测试与研发（Antigravity）
- **修改版本**：`0.2.1`（由 `0.2.0` 升级）
- **修改内容**：
  1. **修复加号面板媒体/文件动作未触发 Op 与发送消息**：
     - 在 `EmKit._registerDefaultIntents` 中补齐 `ComposerPlusActions.image`、`camera`、`video`、`file` 分发逻辑，点击后依次调用 `Ops.mediaPickImage`、`Ops.mediaCapture`、`Ops.mediaPickVideo`、`Ops.filePick`，并将返回的有效 `MediaFile` 自动构造对应消息通过 `Ops.messageSend` 发送。
     - 将大附件上传等待服务端确认超时由 15 秒提升至 45 秒，确保 4MB 视频等大文件在弱网下正常确认。
  2. **修复按住说话语音录制入参类型错误**：
     - 修复 `EmChatPage` 长按语音条调用 `Ops.voiceRecord` 时传入 `null` 触发 `TypeError` 的问题，改为传入合法的 `VoiceRecordInput(maxDurationMs: 60000)`，发送后自动滚动到底部；同步修复语音气泡己方翡翠绿底色下的白色文字/图标对比度，并将视频消息纳入富媒体卡片渲染。
  3. **修复位置/名片选择返回取消时误发消息**：
     - 修复 `BuiltinLocationPlugin` 与 `BuiltinCardPlugin` 在用户点击返回取消选择时错误回退发送默认坐标/首位联系人的问题，取消后正确终止流程。
  4. **完善通讯录搜索跳转与建群群主识别**：
     - `EmAddContactPage` 搜索结果项支持点击直达 `EmUserProfilePage` 发起单聊或管理好友；
     - `Ops.groupCreate` 对 SDK 返回的空 `owner` 使用当前登录用户 ID 兜底，确保建群后立即在群详情展示群主「解散群聊」权限。
  5. **测试验证**：`flutter analyze` 0 issues；`flutter test` 全通过；在真实 `iPhone 13 mini` iOS 模拟器上通过 `flutter-demo` 全量真实交互 + 7 类消息/附件（`image.jpg`、`voice.mp3`、`video.mp4`、`README.md`、位置、名片、文本）端到端发送测试。

## 0.2.0 - 2026-12-20

- **修改人**：Flutter 端研发（Antigravity）
- **修改版本**：`0.2.0`（由 `0.1.0` 升级）
- **修改内容**：
  1. **翡翠绿设计体系与统一公共组件（`em_theme.dart`）**：
     - 严格对齐 `design/uikit-design.html` 与 iOS 端 `v0.2.0` 视觉规范，统一翡翠绿 `#0E8A78` 主色、浅灰绿背景 `#F2F5F4`、纯白卡片 `#FFFFFF`、深绿黑正文 `#16201E`、辅助灰 `#7E8C88`、分割线 `#E4E9E7`、未读红 `#E5484D`。
     - 新增 `EmColors`、`EmTheme.lightTheme()`、`EmAvatar`（确定性四色圆角头像）、`EmSearchBar`、`EmUnreadBadge`、`formatEmTimestamp` 与 `showEmConfirmDialog` 二次确认弹窗工具；`EmKitConfig.primaryColor` 默认值同步升级为 `#0E8A78`。
  2. **三 Tab 主框架（`EmKitHost`）**：
     - 升级为「消息」「通讯录」「我的」三 Tab 底部导航，翡翠绿选中态并实时展示总未读红点与待处理好友申请红点；支持宿主传入自定义 `profilePage` 或使用内置默认「我的」页。
  3. **会话列表、通讯录、真搜索加好友与多选建群**：
     - 会话列表：新增顶部搜索框、圆角彩色头像、时间展示、未读红点、置顶浅绿高亮，删除会话统一带二次确认弹窗；右上角菜单直达发起群聊与添加好友。
     - 通讯录：新增顶部搜索框、「新的朋友」（琥珀彩色图标 + 未处理红点）与「我的群聊」（翡翠绿彩色图标）入口、好友列表搜索过滤。
     - 新增 `EmAddContactPage`：调用 `Ops.contactSearchUser` 对接宿主真模糊搜索，并支持填写验证附言发送好友申请。
     - 重构 `EmContactRequestListPage`：纯白卡片展示完整附言与直接可见的「同意 / 拒绝」按钮。
     - 新增 `EmCreateGroupPage`：支持输入群名称与勾选好友多选建群；删除好友、退出群聊、解散群聊等危险操作统一带二次确认弹窗。
  4. **聊天页与加号面板重构（`EmChatPage`、`EmComposerPlusGrid`）**：
     - 完善键盘避让与点击空白收起键盘/面板；左右圆角彩色头像搭配翡翠绿/纯白微直角气泡；长按弹出消息菜单（复制/撤回/删除/翻译占位等）；
     - 底部输入栏支持语音模式切换、多行输入框、快捷表情面板以及按输入状态自动切换 `+` / 翡翠绿「发送」按钮；升级 4×2 白底图标卡片加号网格。
  5. **测试验证**：`flutter analyze` 0 issues；`flutter test` 26/26 全通过。

## 0.1.0 - 2026-12-20

- **修改人**：Flutter 端研发（Antigravity）
- **修改版本**：`0.1.0`（一期正式版，由 `0.0.1` 升级）
- **修改内容**：
  1. **同步定稿 Catalog**：完整同步 `spec/generated/dart/catalog.dart` 到 `lib/src/generated/catalog.dart`，全面使用生成的 `Ops`、`Intents`、`PageIds`、`EventNames`、`FeatureIds`、`SlotIds`、`ActionListIds`、`MessageTypeIds`、`BuiltinPluginIds`、`FlowNames` 及实体模型。
  2. **补齐数据层与全部一期 Op**：
     - 新增统一内存数据层 `EmDataLayer`（会话置顶+时间排序、活跃消息窗口 `localId -> serverId` 幂等替换、联系人与好友申请、群组与群成员、用户资料缓存与异步 `EmUserProvider`）。
     - 新增一期核心单例 `EmKit` 与 `EmKitConfig`，实现全部一期数据层 Op（登录/登出、会话加载/删除/清记录/标已读/置顶/免打扰、消息发送/重发/历史/撤回/删除/已读回执/下载附件、联系人列表/搜索/好友申请/同意/拒绝/删好友、群列表/详情/建群/改资料/成员/加人/踢人/设管理员/退群/解散/转让群主）。
     - 支持洋葱式 `intercept`、`override`、`on`、收发中间件 `beforeSend`/`afterReceive` 以及统一事件总线 `EmEventBus`（登出不清空宿主监听）。
  3. **插件机制与一期内置插件**：
     - 实现 `EmKitPlugin` / `EmPluginApi`，支持显式注入、加载顺序控制、依赖校验、Op 完整性校验以及所有权冲突检测（支持 `replaces` 显式声明替换）。
     - 内置实现一期插件：`builtin.location`、`builtin.card`、`builtin.media`、`builtin.file`、`builtin.voice`、`builtin.dialog`。
  4. **Flutter 核心 UI 页面**：
     - 实现 `EmKitHost` 入口组件、`EmConversationListPage`、`EmChatPage`（含 7 种消息气泡渲染、插槽扩展点、长按菜单与后续期入口事件、`EmComposerPlusGrid` 分页网格）、`EmContactListPage`、`EmContactRequestListPage`、`EmUserProfilePage`、`EmGroupListPage`、`EmGroupDetailPage`、`EmGroupMemberListPage` 及步骤页（`EmMemberSelectPage`、`EmContactPickPage`、`EmLocationExamplePage`）。
  5. **测试验证**：
     - `flutter analyze` 0 issues；`flutter test` 24/24 全通过；
     - 在 `iPhone 13 mini` 模拟器上通过 `im_flutter_sdk` 5.1.0 全量 E1–E14 真实端到端集成测试（14/14 PASS）。

## 0.0.1

- 初始 Spike 版本，验证 Op/Flow/Intent/NavAdapter 扩展原语与基础真实 SDK 联通。
