# 更新日志（CHANGELOG）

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
