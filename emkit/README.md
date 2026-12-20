# `emkit` — 环信 UIKit 5.x Flutter Package

`emkit` 是基于环信官方 Flutter 5.x SDK（`im_flutter_sdk ^5.1.0`）从头自研的即时通讯 UI 组件库（当前版本 `0.2.4`），提供开箱即用的会话列表、单聊、群聊、通讯录（纯 Dart 零依赖 3834 汉字 A–Z 侧滑索引）、好友申请及微信风七类富媒体消息气泡（支持上传/下载双进度）。

> 完整的界面实拍展示、环境要求、事件监听、常见问题与深度自定义文档，请参阅：
> - 仓库主文档：[../README.md](../README.md)
> - 自定义与插件开发指南：[../docs/customization.md](../docs/customization.md)
> - 版本变更日志：[./CHANGELOG.md](./CHANGELOG.md)

## 安装方式

本包不发布到 pub.dev，请通过 Git URL 或本地路径在宿主 `pubspec.yaml` 中集成：

```yaml
dependencies:
  im_flutter_sdk: ^5.1.0
  emkit:
    git:
      url: https://github.com/Easemob-Community/easemob-uikit-flutter5.x.git
      path: emkit
      ref: 0.2.4
```

## 最小接入示例

```dart
import 'package:emkit/emkit.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:im_flutter_sdk/im_flutter_sdk.dart' as em;

final appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> initEmKit() async {
  await em.ChatClient.getInstance.init(
    em.ChatOptions.withAppKey(
      'your_org#your_app',
      dataSyncType: em.ChatDataSyncType.conversations |
          em.ChatDataSyncType.contacts |
          em.ChatDataSyncType.joinedGroups,
    ),
  );
  await em.ChatClient.getInstance.startCallback();

  EmKit.instance.setup(
    em.ChatClient.getInstance,
    EmKitConfig(
      tokenProvider: (userId) => fetchToken(userId),
      userProvider: (userIds) => fetchUsers(userIds),
      navAdapter: FlutterNavAdapter(navigatorKey: appNavigatorKey),
    ),
  );
}
```

更多五档 UI 定制、消息中间件、Op 拦截覆盖、流程编排与 `EmKitPlugin` 插件开发，请查看 [../docs/customization.md](../docs/customization.md)。
