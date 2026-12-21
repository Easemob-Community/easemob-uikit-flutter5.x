# 环信 UIKit 5.x Flutter 自定义与扩展指南（`emkit`）

> 本文档面向需要深度定制界面样式、消息渲染、业务交互流程或开发独立扩展插件的 Flutter 开发者。所有示例均基于 `emkit 0.3.0` 真实公开 API 编写，完全自包含。
>
> **v0.3.0 二期能力提示**：
> - `SlotIds` 现已支持同一插槽注册多个 Widget 渲染器并按注册顺序纵向叠加（例如 `message.bubbleBottom` 可同时叠加已编辑标注、表情回应胶囊、群话题入口条与译文卡片，互不覆盖）；
> - 二期 5 个内置插件（`builtin.quote` / `builtin.edit` / `builtin.pin` / `builtin.forward` / `builtin.report`）默认加载，宿主均可通过自定义插件声明 `replaces: [BuiltinPluginIds.*]` 无缝替换；
> - 3 个独立插件包（`emkit_reaction` / `emkit_thread` / `emkit_translate`）按需引入后在 `EmKitConfig(plugins: [...])` 中显式注入即可生效。

---

## 一、自定义能力速查表

`emkit` 将定制能力按介入深度划分为 **五档 UI 定制** 与 **四档行为介入**，建议优先从浅层配置入手，避免无谓重写页面：

### 五档 UI 定制（由浅到深）

| 档位 | 定制目标 | 核心 API / 类型 | 典型场景 |
| :---: | :--- | :--- | :--- |
| **第 1 档** | 主题色与设计 Token | `EmTheme.lightTheme()`、`EmColors`、`EmKitConfig.primaryColor` | 切换品牌主色、调整 Material 3 主题 |
| **第 2 档** | 内置交互触发与呈现样式 | `EmKitConfig.messageLongPressStyle`、`conversationTriggerStyle`、`composerPlusColumns` / `composerPlusRows` | 长按改气泡菜单、会话切换侧滑/长按、调整加号网格列数 |
| **第 3 档** | 菜单与面板动作列表定制 | `EmKit.instance.registerActionsFilter<T>(actionListId, filter)`、`EmAction`、`ActionListIds` | 增删改排序加号面板、消息长按、会话长按动作 |
| **第 4 档** | 自定义动作呈现器 | `EmKit.instance.resolveActions<T>(...)` + 宿主自绘 UI + 调用 `action.perform()` | 用自定义毛玻璃弹层/浮条渲染动作列表，复用 kit 业务逻辑 |
| **第 5 档** | Widget 局部插槽与整页替换 | `EmKit.instance.registerSlot<T>(slotId, builder)`、`SlotIds`、`registerPage(pageId, builder)`、`PageIds` | 气泡上下追加标签、输入框上方加引用条、聊天顶部公告横幅、替换整页 |

### 四档行为介入（统一基于 `Op<I, O>`）

| 档位 | 介入方式 | 核心 API | 典型场景 |
| :---: | :--- | :--- | :--- |
| **第 1 档** | 默认行为 | 无需配置 | 直接使用 `emkit` 内置 SDK 封装与默认流程 |
| **第 2 档** | 观察结果 | `EmKit.instance.on(op, (input, output) => ...)` | 发送消息后埋点、加好友成功后统计 |
| **第 3 档** | 洋葱式拦截 | `EmKit.instance.intercept(op, (input, next) => ...)` | 敏感词校验、建群前同步业务权限、改写输入或输出 |
| **第 4 档** | 完全替换 | `EmKit.instance.override(op, (input) => ...)` | 替换 `Ops.contactSearchUser` 走业务模糊搜索、接入原生相册/地图/语音 |

---

## 二、第 1–2 档：主题 Token 与内置交互配置

### 1. 主题色与设计 Token（翡翠绿设计体系）

`emkit` 默认采用翡翠绿设计规范，全部色板常量集中定义在 `EmColors`，并提供开箱即用的 `EmTheme.lightTheme()`：

| 常量（`EmColors`） | 色值 | 用途说明 |
| :--- | :--- | :--- |
| `EmColors.brand` | `#0E8A78` | 翡翠绿品牌主色、选中态、己方气泡与主按钮 |
| `EmColors.brandSoft` | `#D9ECE8` | 翡翠绿浅色强调底 |
| `EmColors.background` | `#F2F5F4` | 浅灰绿页面底色 |
| `EmColors.surface` | `#FFFFFF` | 纯白卡片、导航栏与对方气泡底色 |
| `EmColors.soft` | `#EDF3F1` | 柔和浅绿输入框与置顶会话底色 |
| `EmColors.ink` | `#16201E` | 深绿黑正文主文字 |
| `EmColors.muted` | `#7E8C88` | 辅助灰说明文字与时间戳 |
| `EmColors.line` | `#E4E9E7` | 浅灰分割线与卡片描边 |
| `EmColors.badge` | `#E5484D` | 未读红点与危险操作警示红 |

在 `MaterialApp` 中可直接使用 `EmTheme.lightTheme()`，也可在其基础上 `copyWith` 微调；同时在 `EmKitConfig` 中配置 `primaryColor`：

```dart
MaterialApp(
  theme: EmTheme.lightTheme().copyWith(
    colorScheme: EmTheme.lightTheme().colorScheme.copyWith(
      primary: const Color(0xFF2563EB), // 替换为品牌深海蓝
    ),
  ),
  // ...
);
```

#### 实拍效果对比（默认翡翠绿 vs 品牌深海蓝 `#2563EB` + 14px 圆角）

| 默认翡翠绿主题（`#0E8A78`） | 品牌深海蓝主题（`#2563EB` + 14px 圆角） |
| :---: | :---: |
| <img src="images/06_chat.png" width="260" alt="默认翡翠绿聊天页" /> | <img src="images/custom/custom_01_theme_brand.png" width="260" alt="品牌深海蓝定制聊天页" /> |

### 2. 内置交互触发与呈现样式

所有集中配置都在 `EmKit.instance.setup(...)` 时通过 `EmKitConfig` 一次性注入，不散落在全局静态变量中：

```dart
EmKit.instance.setup(
  em.ChatClient.getInstance,
  EmKitConfig(
    tokenProvider: fetchToken,
    userProvider: fetchUsers,
    navAdapter: FlutterNavAdapter(navigatorKey: appNavigatorKey),
    // 主题主色（默认翡翠绿 #0E8A78）
    primaryColor: const Color(0xFF0E8A78),
    // 消息长按呈现样式：bottomSheet（底部面板，默认）或 popupMenu（气泡弹出菜单）
    messageLongPressStyle: EmLongPressPresenterStyle.popupMenu,
    // 会话列表操作触发方式：longPress / swipe / both（默认 both）
    conversationTriggerStyle: EmConversationTriggerStyle.both,
    // 加号面板网格布局（默认每行 4 列、每页 2 行）
    composerPlusColumns: 4,
    composerPlusRows: 2,
  ),
);
```

---

## 三、第 3–4 档：菜单动作 `actions` 定制与自定义呈现器

`emkit` 将一个交互拆分为 **动作（`EmAction`）**、**触发（Trigger）** 与 **呈现（Presenter）** 三部分。

### 1. 第 3 档：使用 `registerActionsFilter` 定制动作列表

通过 `EmKit.instance.registerActionsFilter<T>(actionListId, filter)` 拿到默认动作列表 `defaults`，可自由增删、隐藏、改序或通过 `copyWith` 修改文案与图标。

一期内置的 `ActionListIds` 常量及对应模型类型 `T`：
- `ActionListIds.composerPlus`（`T = String`，值为 `conversationId`）：加号面板网格动作
- `ActionListIds.messageLongPress`（`T = Message`）：消息长按菜单
- `ActionListIds.conversationLongPress`（`T = Conversation`）：会话长按菜单
- `ActionListIds.conversationSwipe`（`T = Conversation`）：会话侧滑按钮
- `ActionListIds.chatHeaderActions`、`userProfileActions`、`groupDetailActions`、`groupMemberActions`

示例：在加号面板中隐藏“快捷回复”，并新增一个业务专属的“发送订单”按钮：

```dart
EmKit.instance.registerActionsFilter<String>(
  ActionListIds.composerPlus,
  (BuildContext context, String conversationId, List<EmAction> defaults) {
    // 1. 过滤掉不需要的内置项
    final list = defaults
        .where((a) => a.id != ComposerPlusActions.quickReply)
        .toList();

    // 2. 追加自定义业务动作
    list.add(
      EmAction(
        id: 'biz.sendOrder',
        label: '发送订单',
        icon: Icons.receipt_long_outlined,
        style: EmActionStyle.primary,
        placement: EmActionPlacement.grid,
        perform: () async {
          // 调用宿主订单选择逻辑或触发自定义 Intent
          EmKit.instance.emitFeedback('info', '正在为会话 $conversationId 选择订单');
        },
      ),
    );
    return list;
  },
);
```

#### 实拍效果对比（默认加号面板 vs 隐藏音视频并追加自定义业务按钮）

| 默认加号面板 | 定制加号面板（隐藏音视频 + 追加发送订单/发起审批） |
| :---: | :---: |
| <img src="images/08_chat_plus.png" width="260" alt="默认加号面板" /> | <img src="images/custom/custom_02_plus_actions.png" width="260" alt="定制加号面板" /> |

示例：定制消息长按菜单，仅保留复制、撤回、删除并修改删除文案：

```dart
EmKit.instance.registerActionsFilter<Message>(
  ActionListIds.messageLongPress,
  (BuildContext context, Message message, List<EmAction> defaults) {
    return defaults
        .where((a) => const {
              MessageLongPressActions.copy,
              MessageLongPressActions.recall,
              MessageLongPressActions.delete,
            }.contains(a.id))
        .map((a) => a.id == MessageLongPressActions.delete
            ? a.copyWith(label: '彻底删除', style: EmActionStyle.destructive)
            : a)
        .toList();
  },
);
```

### 2. 第 4 档：自定义呈现器（复用动作业务逻辑）

如果你希望完全自己绘制弹出面板（例如毛玻璃横排菜单或品牌样式底部抽屉），无需重新实现复制/撤回/置顶/删除等业务逻辑：只需调用 `EmKit.instance.resolveActions<T>(...)` 获取已过滤的可见 `List<EmAction>`，在自定义 Widget 中渲染按钮，点击时调用 `await action.perform()` 即可。

```dart
Future<void> showCustomActionSheet(
  BuildContext context,
  Message message,
  List<EmAction> defaultActions,
) async {
  // 经过所有已注册的 ActionsFilter 过滤并筛掉 visible == false 的项
  final actions = EmKit.instance.resolveActions<Message>(
    ActionListIds.messageLongPress,
    context,
    message,
    defaultActions,
  );

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: EmColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Wrap(
        children: actions
            .map(
              (action) => ListTile(
                leading: action.icon != null ? Icon(action.icon) : null,
                title: Text(
                  action.label,
                  style: TextStyle(
                    color: action.style == EmActionStyle.destructive
                        ? EmColors.badge
                        : EmColors.ink,
                  ),
                ),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  // 直接执行 kit 内置的业务逻辑
                  await action.perform();
                },
              ),
            )
            .toList(),
      ),
    ),
  );
}
```

---

## 四、第 5 档：Widget 局部渲染插槽与整页替换

### 1. 局部渲染插槽（`registerSlot` + `SlotIds`）

所有渲染插槽采用统一签名 `EmSlotBuilder<T> = Widget? Function(BuildContext context, T model, Widget defaultWidget)`：
- 返回 `null`：保持 `emkit` 默认渲染；
- 返回包裹后的 `Widget`（内部可包含 `defaultWidget`）：在不破坏原交互的前提下扩展局部样式或内容；
- 列表/面板容器同样遵循 `header / item / footer` 插槽约定，由容器负责安全区、点击热区与动画，宿主只负责绘制内容。

一期已接入的 `SlotIds` 一览：

| 插槽常量（`SlotIds`） | 模型类型 `T` | 渲染位置 |
| :--- | :--- | :--- |
| `SlotIds.chatBanner` | `String`（`conversationId`） | 聊天页 AppBar 下方顶部横幅（如交易提醒、群公告） |
| `SlotIds.messageBubbleTop` | `Message` | 单条消息气泡上方（如成员身份头衔） |
| `SlotIds.messageBubbleBottom` | `Message` | 单条消息气泡下方（如表情回应、已读详情条） |
| `SlotIds.messageStatus` | `Message` | 消息状态指示区域（发送中/失败重试图标） |
| `SlotIds.composerTop` | `String`（`conversationId`） | 输入框上方（如引用回复预览条、快捷短语栏） |
| `SlotIds.composerBottom` | `String`（`conversationId`） | 输入框下方（如免责声明、业务工具条） |
| `SlotIds.conversationItemTrailing` | `Conversation` | 会话列表项右侧（可包裹默认时间+未读红点） |

示例：在聊天页顶部插入防诈骗横幅，并在每条消息气泡下方追加来源标签：

```dart
// 聊天页顶部横幅
EmKit.instance.registerSlot<String>(
  SlotIds.chatBanner,
  (context, conversationId, defaultWidget) {
    return Container(
      width: double.infinity,
      color: EmColors.brandSoft,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: const Text(
        '安全提示：请勿轻信陌生人转账要求',
        style: TextStyle(fontSize: 12, color: EmColors.brand),
      ),
    );
  },
);

// 气泡下方追加扩展标签（保留 defaultWidget）
EmKit.instance.registerSlot<Message>(
  SlotIds.messageBubbleBottom,
  (context, message, defaultWidget) {
    final tag = message.ext['bizTag'];
    if (tag == null || tag.isEmpty) return null; // 返回 null 保持默认
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        defaultWidget,
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '#$tag',
            style: const TextStyle(fontSize: 11, color: EmColors.muted),
          ),
        ),
      ],
    );
  },
);
```

#### 实拍效果对比（默认聊天页 vs 顶部业务横幅 + 气泡底部业务标签）

| 默认聊天页 | 局部插槽定制（`chatBanner` + `messageBubbleBottom`） |
| :---: | :---: |
| <img src="images/06_chat.png" width="260" alt="默认聊天页" /> | <img src="images/custom/custom_03_slots.png" width="260" alt="局部插槽定制聊天页" /> |

### 2. 整页替换（`registerPage` + `PageIds`）

当局部插槽不足以满足需求时，可通过 `EmKit.instance.registerPage(pageId, builder)` 替换指定页面工厂（`PageIds.chat`、`PageIds.userProfile`、`PageIds.groupDetail`、`PageIds.locationExample` 等）：

```dart
EmKit.instance.registerPage(
  PageIds.userProfile,
  (String userId) => MyCustomUserProfilePage(userId: userId),
);
```

---

## 五、消息管道中间件与全局渲染器（端到端案例：位置静态地图卡片）

`emkit` 提供全局收发消息管道与全局消息渲染器：
- `addBeforeSendMiddleware`：发送前修改消息（如注入 `ext` 字段）或返回 `null` 取消发送；
- `addAfterReceiveMiddleware`：接收后补齐/改写消息或返回 `null` 过滤消息；
- `registerMessageRenderer(typeId, renderer)`：按 `MessageTypeIds` 或自定义消息事件名全局注册一次，在消息列表等位置统一生效。

下面给出一个**完整、真实可落地的端到端案例**（源自 `flutter-demo` 真实实现）：
1. 发送位置消息前，在 `beforeSend` 中自动将静态地图预览图 URL 写入 `message.ext['thumbnailUrl']`；
2. 收到对端位置消息后，在 `afterReceive` 中做兜底补齐（兼容未携带 `thumbnailUrl` 的旧端消息），确保**收发双方向**一致展示；
3. 通过 `registerMessageRenderer(MessageTypeIds.location, ...)` 将位置消息渲染为微信风格静态地图卡片；
4. 通过 `override(Ops.locationView, ...)` 接管点击卡片后的查看详情交互。

```dart
import 'dart:async';

import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;

/// 1. 构造静态地图 PNG 地址（生产环境可替换为高德/腾讯/Mapbox 静态图接口）
String buildStaticMapUrl(Location loc, {required String mapBaseUrl}) {
  final encodedName = Uri.encodeComponent(loc.name ?? '位置');
  return '$mapBaseUrl/api/mock-map?lat=${loc.latitude}&lng=${loc.longitude}&name=$encodedName';
}

/// 2. 为位置消息复制并补齐 ext['thumbnailUrl']（不可变 Message 安全拷贝）
Message _ensureLocationThumbnailExt(Message message, {required String mapBaseUrl}) {
  if (message.type != MessageType.location || message.location == null) {
    return message;
  }
  final existingThumb = message.ext['thumbnailUrl'];
  if (existingThumb != null && existingThumb.isNotEmpty) {
    return message;
  }
  final nextExt = Map<String, String>.from(message.ext)
    ..['thumbnailUrl'] = buildStaticMapUrl(
      message.location!,
      mapBaseUrl: mapBaseUrl,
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

/// 3. 在 EmKit.instance.setup(...) 之后一次性注册收发中间件、渲染器与点击行为
void configureLocationMapCard(
  EmKit kit, {
  required GlobalKey<NavigatorState> navigatorKey,
  required String mapBaseUrl,
}) {
  // 发送前写入 ext['thumbnailUrl']，随环信消息 attributes 一起发往对端
  kit.addBeforeSendMiddleware((message) async {
    return _ensureLocationThumbnailExt(message, mapBaseUrl: mapBaseUrl);
  });

  // 接收后兜底补齐 ext['thumbnailUrl']，确保接收方也能展示静态地图卡片
  kit.addAfterReceiveMiddleware((message) async {
    return _ensureLocationThumbnailExt(message, mapBaseUrl: mapBaseUrl);
  });

  // 全局注册位置消息渲染器（发送方与接收方统一生效）
  kit.registerMessageRenderer(MessageTypeIds.location, (context, message) {
    final loc = message.location;
    if (loc == null) return const SizedBox.shrink();

    final thumb = (message.ext['thumbnailUrl']?.isNotEmpty ?? false)
        ? message.ext['thumbnailUrl']!
        : buildStaticMapUrl(loc, mapBaseUrl: mapBaseUrl);

    return LocationMapCardBubble(
      title: (loc.name?.isNotEmpty ?? false) ? loc.name! : '位置',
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

  // 覆盖 Ops.locationView：点击卡片时弹出位置详情（或跳转三方地图导航）
  kit.override(Ops.locationView, (LocationViewInput input) async {
    final ctx = navigatorKey.currentContext;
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

/// 4. 微信风格位置静态地图卡片 Widget
class LocationMapCardBubble extends StatelessWidget {
  final String title;
  final String address;
  final String thumbnailUrl;
  final VoidCallback? onTap;

  const LocationMapCardBubble({
    super.key,
    required this.title,
    required this.address,
    required this.thumbnailUrl,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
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
            // 上半部分：位置主标题与详细地址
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
                    style: const TextStyle(fontSize: 11.5, color: EmColors.muted),
                  ),
                ],
              ),
            ),
            // 下半部分：110px 静态地图缩略图（加载失败自动降级占位）
            SizedBox(
              width: double.infinity,
              height: 110,
              child: Image.network(
                thumbnailUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: EmColors.soft,
                  alignment: Alignment.center,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.location_on_rounded, color: EmColors.brand, size: 20),
                      SizedBox(width: 4),
                      Text('地图预览', style: TextStyle(fontSize: 12, color: EmColors.muted)),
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
```

#### 实拍效果对比（默认聊天页 vs 收发双方向位置静态地图卡片渲染器）

| 默认聊天页 | 消息管道 + 全局位置静态地图卡片（收发双方向） |
| :---: | :---: |
| <img src="images/06_chat.png" width="260" alt="默认聊天页" /> | <img src="images/custom/custom_04_custom_renderer.png" width="260" alt="自定义位置静态地图卡片" /> |

---

## 六、Op 介入、意图改绑、流程编排与数据层写入

### 1. Op 四档介入：`on` / `intercept` / `override`

所有业务操作均定义为强类型 `Op<Input, Output>`（集中在 `Ops` 常量类中）：

```dart
// (1) on：只读观察结果（例如埋点）
EmKit.instance.on(Ops.messageSend, (MessageSendInput input, MessageSendOutput output) {
  debugPrint('消息发送完成：${output.message.messageId}');
});

// (2) intercept：洋葱式拦截（可改输入、改输出或取消执行；后注册的在最外层）
EmKit.instance.intercept(Ops.groupCreate, (GroupCreateInput input, next) async {
  if (input.name.trim().length < 2) {
    EmKit.instance.emitFeedback('error', '群名称至少 2 个字');
    throw StateError('群名称过短');
  }
  final out = await next(input);
  // 建群成功后同步通知业务服务端
  await syncGroupToAppServer(out.group.groupId, input.name);
  return out;
});

// (3) override：完全替换实现（例如替换用户搜索对接 AppServer 模糊搜索）
EmKit.instance.override(Ops.contactSearchUser, (ContactSearchUserInput input) async {
  final users = await searchUsersFromAppServer(input.keyword);
  // 同步写入内存数据层，后续会话/资料页可直接展示昵称与头像
  EmKit.instance.dataLayer.upsertUsers(users);
  return ContactSearchUserOutput(items: users);
});
```

### 2. 意图路由改绑（`intents.bind`）

页面交互只发出命名意图（`Intents`），不写死页面跳转。宿主可以通过 `EmKit.instance.intents.bind(...)` 接管任意意图并路由到自己的业务页面：

```dart
// 改绑「点击群成员」意图，跳转到宿主自己的员工名片页
EmKit.instance.intents.bind(
  Intents.groupMemberTap,
  (GroupMemberTapPayload payload) {
    appNavigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => MyEmployeeDetailPage(
          userId: payload.userId,
          groupId: payload.groupId,
        ),
      ),
    );
  },
);
```

### 3. 流程步骤编排（`EmFlow`：`insertBefore` / `insertAfter` / `replace` / `remove`）

多步骤交互（如删除会话、退群、解散群聊、撤回消息、发送位置、发送名片等）以 `EmFlow` 声明为可编辑的步骤列表。所有内置流程名在 `FlowNames`、步骤 ID 在 `*FlowSteps` 中公开定义。

> **注意**：若 `insertBefore / insertAfter / replace` 找不到目标 `stepId`，会直接抛出 `StateError`，不会静默跳过。

```dart
final sendCardFlow = EmKit.instance.getFlow(FlowNames.messageSendCardFlow);
if (sendCardFlow != null) {
  // 在「发送」步骤前插入自定义风控校验步骤
  sendCardFlow.insertBefore(
    MessageSendCardFlowSteps.send,
    EmStep('bizRiskCheck', (Session session) async {
      final passed = await checkRiskPolicy();
      return passed ? StepResult.ok(true) : StepResult.cancel;
    }),
  );

  // 如不需要发送名片前的二次确认弹窗，也可以直接移除 confirm 步骤
  // sendCardFlow.remove(MessageSendCardFlowSteps.confirm);
}
```

每个步骤函数返回：
- `StepResult.ok(value)`：进入下一步；
- `StepResult.back`：回到上一步（第一步返回 `back` 等价于取消流程）；
- `StepResult.cancel`：立即结束流程并派发 `EventNames.flowCancelled`。

### 4. 在流程中推入宿主页面并等待结果（`presentForResult`）

当你把宿主自己的页面放进 `EmFlow` 步骤或 `Op` 实现中时，调用 `EmKit.instance.presentForResult<T>(...)` 即可统一接管页面栈与系统返回识别（用户正常完成调用 `complete(value)` 返回 `StepResult.ok(value)`，直接关闭或按系统返回键自动识别为 `StepResult.back`）：

```dart
final result = await EmKit.instance.presentForResult<String>(
  (complete) => MyCustomReasonInputPage(
    onSubmitted: (reason) => complete(reason),
  ),
);
if (result.isOk) {
  debugPrint('用户提交原因：${result.value}');
}
```

### 5. 主动向数据层写入资料（`dataLayer.upsertUsers`）

`EmDataLayer` 所有写入均按主键幂等 `upsert`，不会因为后续 SDK 回调产生重复数据。当宿主通过业务接口拿到最新昵称、头像后，可随时主动写入，会话列表、聊天页与通讯录会自动刷新：

```dart
EmKit.instance.dataLayer.upsertUsers([
  const User(
    userId: 'alice',
    nickname: '林知夏',
    avatarUrl: 'https://example.com/avatar/alice.png',
  ),
]);
```

---

## 七、插件开发（`EmKitPlugin`、`replaces` 与冲突治理）

复杂扩展能力（如接入高德/腾讯地图 SDK、接入企业自定义消息、接入音视频通话 SDK）推荐封装为独立的 `EmKitPlugin`，在 `EmKitConfig(plugins: [...])` 中显式注入，避免直接修改 kit 源码。

### 1. 插件加载顺序与优先级

在 `EmKit.instance.setup(...)` 中按严格顺序加载：
1. **kit 核心数据层 Op**（所有者 `core`）；
2. **一期内置插件**（当 `enableBuiltinPlugins == true` 时自动加载）：
   - `builtin.dialog`（确认弹窗 `Ops.dialogConfirm`、成员多选 `Ops.membersSelect`）
   - `BuiltinPluginIds.location`（`builtin.location`）
   - `BuiltinPluginIds.card`（`builtin.card`）
   - `BuiltinPluginIds.media`（`builtin.media`）
   - `BuiltinPluginIds.file`（`builtin.file`）
   - `BuiltinPluginIds.voice`（`builtin.voice`）
3. **宿主显式传入的插件列表**（`EmKitConfig.plugins`，按数组顺序安装）；
4. **宿主在 `setup` 之后直接调用的扩展 API**（所有者 `host`，优先级最高）。

### 2. 冲突治理与依赖校验规则

- **所有权冲突直接报错（`EmPluginError`）**：每个 `Op`、消息渲染器（`typeId`）、页面工厂（`pageId`）同一时刻只允许一个所有者。两个第三方插件注册或 `overrideOp` 同一项时，`setup` 阶段立即抛出 `EmPluginError` 并指出冲突双方；
- **替换内置插件不算冲突**：第三方插件直接覆盖 `builtin.*` 插件提供的能力默认允许，无需额外声明；
- **替换其他第三方插件**：必须在新插件的 `replaces` 列表中显式声明被替换插件的 `id`；
- **依赖声明与 Op 完整性校验**：插件可通过 `requires` 声明前置插件 ID，通过 `api.declareRequiredOp(op.name)` 声明运行时依赖的外部 Op；不满足时在 `setup` 阶段即刻抛出 `EmPluginError`，避免延迟到运行时才崩溃。

### 3. 完整插件示例：替换内置位置插件接入高德地图

```dart
import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;

/// 自定义高德地图插件：替换内置 builtin.location，提供真实选点、气泡渲染与地图查看
class AMapLocationPlugin extends EmKitPlugin {
  final String apiKey;

  AMapLocationPlugin({required this.apiKey});

  @override
  String get id => 'com.example.amap_location';

  @override
  String get version => '1.0.0';

  /// 可选：若需要替换其他第三方地图插件，在此声明其 ID；替换内置插件本身已默认允许
  @override
  List<String> get replaces => const [BuiltinPluginIds.location];

  @override
  void install(EmPluginApi api) {
    // 声明本插件依赖 message.send 操作（setup 结束时自动校验）
    api.declareRequiredOp(Ops.messageSend.name);

    // 1. 替换位置选择 Op：打开高德选点页面
    api.overrideOp(Ops.locationPick, (void _) async {
      final res = await EmKit.instance.presentForResult<Location>(
        (complete) => MyAMapPickerPage(
          apiKey: apiKey,
          onPicked: complete,
        ),
      );
      if (res.isOk) {
        return LocationPickOutput(location: res.value);
      }
      // 返回空坐标表示用户取消选择，内置发送位置流程会自动终止
      return const LocationPickOutput(
        location: Location(latitude: 0, longitude: 0),
      );
    });

    // 2. 替换位置查看 Op
    api.overrideOp(Ops.locationView, (LocationViewInput input) async {
      // 打开高德全屏地图与导航
      debugPrint('打开高德地图查看：${input.location.name}');
    });

    // 3. 替换位置消息全局渲染器
    api.registerMessageRenderer(MessageTypeIds.location, (context, message) {
      final loc = message.location;
      if (loc == null) return const SizedBox.shrink();
      return Container(
        width: 220,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: EmColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: EmColors.line),
        ),
        child: Text(loc.name ?? '高德位置'),
      );
    });
  }

  @override
  void onLogin(String userId) {
    // 登录成功后的插件初始化
  }

  @override
  void onLogout() {
    // 登出时清理插件本地缓存
  }
}

/// 宿主在 setup 时显式注入插件
void setupWithPlugins() {
  EmKit.instance.setup(
    em.ChatClient.getInstance,
    EmKitConfig(
      tokenProvider: fetchToken,
      userProvider: fetchUsers,
      navAdapter: FlutterNavAdapter(navigatorKey: appNavigatorKey),
      plugins: [
        AMapLocationPlugin(apiKey: 'your-amap-key'),
      ],
    ),
  );
}
```
