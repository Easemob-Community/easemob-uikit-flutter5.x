import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_kit.dart';
import '../core/em_plugin.dart';
import '../generated/catalog.dart';
import '../nav_adapter.dart';
import '../ui/em_rich_bubbles.dart';
import '../ui/em_step_pages.dart';
import '../ui/em_theme.dart';
import 'phase2_builtin_plugins.dart';

/// 构建默认加载的全部内置插件列表（一期 6 个 + 二期 5 个）。
/// 第三方插件可通过 `replaces` 或直接替换内置插件的能力而不会触发冲突错误。
List<EmKitPlugin> createBuiltinPlugins(EmKit kit) {
  return [
    BuiltinDialogPlugin(kit),
    BuiltinLocationPlugin(kit),
    BuiltinCardPlugin(kit),
    BuiltinMediaPlugin(kit),
    BuiltinFilePlugin(kit),
    BuiltinVoicePlugin(kit),
    // 二期内置插件
    BuiltinQuotePlugin(kit),
    BuiltinEditPlugin(kit),
    BuiltinPinPlugin(kit),
    BuiltinForwardPlugin(kit),
    BuiltinReportPlugin(kit),
  ];
}

/// 内置通用交互插件：提供确认弹窗（dialog.confirm）与成员选择器（members.select）。
class BuiltinDialogPlugin extends EmKitPlugin {
  final EmKit _kit;
  BuiltinDialogPlugin(this._kit);

  @override
  String get id => 'builtin.dialog';

  @override
  void install(EmPluginApi api) {
    // 确认弹窗 Op
    api.registerOp(Ops.dialogConfirm, (DialogConfirmInput input) async {
      final adapter = _kit.navAdapter;
      if (adapter is FlutterNavAdapter &&
          adapter.navigatorKey.currentContext != null) {
        final ctx = adapter.navigatorKey.currentContext!;
        final confirmed = await showEmConfirmDialog(
          ctx,
          title: input.title,
          message: input.message ?? '',
          confirmText: input.confirmText ?? '确定',
          destructive: input.destructive,
        );
        return DialogConfirmOutput(confirmed: confirmed);
      }
      // 无 UI 上下文时默认返回确认（便于纯逻辑单元测试，宿主可通过 override 自定义）
      return const DialogConfirmOutput(confirmed: true);
    });

    // 成员多选 Op
    api.registerOp(Ops.membersSelect, (MembersSelectInput input) async {
      final adapter = _kit.navAdapter;
      final candidates = _resolveCandidates(input.source, input.groupId)
          .where((u) => !input.excluded.contains(u.userId))
          .toList();
      if (adapter != null) {
        final res = await adapter.push<List<String>>(
          EmMemberSelectPage(
            candidates: candidates,
            preselected: input.preselected,
            minCount: input.min,
            maxCount: input.max,
          ),
        );
        if (res.isOk) {
          return MembersSelectOutput(userIds: res.value);
        }
        return const MembersSelectOutput(userIds: []);
      }
      return MembersSelectOutput(userIds: input.preselected);
    });
  }

  List<User> _resolveCandidates(CandidateSource source, String? groupId) {
    if (source == CandidateSource.groupMembers && groupId != null) {
      return _kit.dataLayer
          .groupMembers(groupId)
          .map((m) => _kit.dataLayer.getUser(m.userId) ?? User(userId: m.userId))
          .toList();
    }
    return _kit.dataLayer.contacts;
  }
}

/// 内置位置插件（builtin.location）：示例位置页、默认位置气泡、location.view 提示。
class BuiltinLocationPlugin extends EmKitPlugin {
  final EmKit _kit;
  BuiltinLocationPlugin(this._kit);

  @override
  String get id => BuiltinPluginIds.location;

  @override
  void install(EmPluginApi api) {
    // 位置选择：打开示例位置页；用户返回取消时返回空坐标以终止发送流程，无导航时返回默认示例坐标
    api.registerOp(Ops.locationPick, (void _) async {
      final adapter = _kit.navAdapter;
      if (adapter != null) {
        final res = await adapter.push<Location>(const EmLocationExamplePage());
        if (res.isOk) {
          return LocationPickOutput(location: res.value);
        }
        // 用户点击返回取消选择，返回空位置标记
        return const LocationPickOutput(
          location: Location(latitude: 0, longitude: 0),
        );
      }
      return const LocationPickOutput(
        location: Location(
          latitude: 39.908823,
          longitude: 116.397470,
          name: '环信示例位置',
          address: '北京市海淀区中关村软件园',
        ),
      );
    });

    // 位置查看：内置占位，触发 feature.custom 交由宿主或地图插件接管
    api.registerOp(Ops.locationView, (LocationViewInput input) async {
      _kit.events.emit(
        EventNames.featureCustom,
        const FeatureCustomPayload(actionId: 'location.view'),
      );
    });

    // 默认位置气泡渲染器
    api.registerMessageRenderer(MessageTypeIds.location, (context, message) {
      final loc = message.location;
      return InkWell(
        onTap: () {
          if (loc != null) {
            _kit.run(
              Ops.locationView,
              LocationViewInput(location: loc, messageId: message.messageId),
            );
          }
        },
        child: Container(
          width: 220,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.location_on, color: Colors.redAccent, size: 18),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      loc?.name ?? '位置信息',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              if (loc?.address != null && loc!.address!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  loc.address!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                '${loc?.latitude.toStringAsFixed(4) ?? '0'}, ${loc?.longitude.toStringAsFixed(4) ?? '0'}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
            ],
          ),
        ),
      );
    });
  }
}

/// 内置名片插件（builtin.card）：单选联系人与名片气泡渲染。
class BuiltinCardPlugin extends EmKitPlugin {
  final EmKit _kit;
  BuiltinCardPlugin(this._kit);

  @override
  String get id => BuiltinPluginIds.card;

  @override
  void install(EmPluginApi api) {
    api.registerOp(Ops.contactPick, (ContactPickInput input) async {
      final candidates = input.source == CandidateSource.groupMembers &&
              input.groupId != null
          ? _kit.dataLayer
              .groupMembers(input.groupId!)
              .map(
                (m) => _kit.dataLayer.getUser(m.userId) ?? User(userId: m.userId),
              )
              .toList()
          : _kit.dataLayer.contacts;

      final adapter = _kit.navAdapter;
      if (adapter != null) {
        final res = await adapter.push<String>(
          EmContactPickPage(candidates: candidates),
        );
        if (res.isOk) {
          return ContactPickOutput(userId: res.value);
        }
        // 用户点击返回取消选择，返回空 userId 终止流程
        return const ContactPickOutput(userId: '');
      }
      final fallback = candidates.isNotEmpty ? candidates.first.userId : '';
      return ContactPickOutput(userId: fallback);
    });

    api.registerMessageRenderer(MessageTypeIds.userCard, (context, message) {
      final card = message.card;
      final displayName = card?.nickname ?? card?.userId ?? '未知用户';
      return Container(
        width: 210,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  child: Text(
                    displayName.isNotEmpty ? displayName[0].toUpperCase() : '?',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        card?.userId ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 12),
            Text(
              '个人名片',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ],
        ),
      );
    });
  }
}

/// 内置媒体插件（builtin.media）：图片/视频/拍摄占位 Op 与图片/视频气泡渲染。
class BuiltinMediaPlugin extends EmKitPlugin {
  final EmKit _kit;
  BuiltinMediaPlugin(this._kit);

  @override
  String get id => BuiltinPluginIds.media;

  @override
  void install(EmPluginApi api) {
    api.registerOp(Ops.mediaPickImage, (MediaPickImageInput input) async {
      _kit.events.emit(
        EventNames.featureCustom,
        const FeatureCustomPayload(actionId: 'media.pickImage'),
      );
      return const MediaPickImageOutput(files: []);
    });

    api.registerOp(Ops.mediaPickVideo, (void _) async {
      _kit.events.emit(
        EventNames.featureCustom,
        const FeatureCustomPayload(actionId: 'media.pickVideo'),
      );
      return const MediaPickVideoOutput(file: MediaFile(localPath: ''));
    });

    api.registerOp(Ops.mediaCapture, (MediaCaptureInput input) async {
      _kit.events.emit(
        EventNames.featureCustom,
        const FeatureCustomPayload(actionId: 'media.capture'),
      );
      return const MediaCaptureOutput(file: MediaFile(localPath: ''));
    });

    // 纯净圆角图片气泡渲染器（无外层多余绿/白框，支持上传/下载进度遮罩）
    api.registerMessageRenderer(MessageTypeIds.image, (context, message) {
      return EmImageBubble(message: message, kit: _kit);
    });

    // 微信风视频三态气泡渲染器（封面 + 底部渐变 + 时长 + 播放/下载/环形进度三态）
    api.registerMessageRenderer(MessageTypeIds.video, (context, message) {
      return EmVideoBubble(message: message, kit: _kit);
    });
  }
}

/// 内置文件插件（builtin.file）：文件选择占位与文件气泡渲染。
class BuiltinFilePlugin extends EmKitPlugin {
  final EmKit _kit;
  BuiltinFilePlugin(this._kit);

  @override
  String get id => BuiltinPluginIds.file;

  @override
  void install(EmPluginApi api) {
    api.registerOp(Ops.filePick, (void _) async {
      _kit.events.emit(
        EventNames.featureCustom,
        const FeatureCustomPayload(actionId: 'file.pick'),
      );
      return const FilePickOutput(file: MediaFile(localPath: ''));
    });

    // 微信风纯白圆角文件卡片渲染器
    api.registerMessageRenderer(MessageTypeIds.file, (context, message) {
      return EmFileBubble(message: message, kit: _kit);
    });
  }
}

/// 内置语音插件（builtin.voice）：录音占位与语音气泡渲染。
class BuiltinVoicePlugin extends EmKitPlugin {
  final EmKit _kit;
  BuiltinVoicePlugin(this._kit);

  @override
  String get id => BuiltinPluginIds.voice;

  @override
  void install(EmPluginApi api) {
    api.registerOp(Ops.voiceRecord, (VoiceRecordInput input) async {
      _kit.events.emit(
        EventNames.featureCustom,
        const FeatureCustomPayload(actionId: 'voice.record'),
      );
      return const VoiceRecordOutput(file: MediaFile(localPath: ''));
    });

    // 微信风语音条渲染器（弹性宽度 + 三道声波逐级律动动画 + 秒数/上传下载实时进度）
    api.registerMessageRenderer(MessageTypeIds.voice, (context, message) {
      return EmVoiceBubble(message: message, kit: _kit);
    });
  }
}
