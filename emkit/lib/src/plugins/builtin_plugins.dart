import 'dart:io';

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_kit.dart';
import '../core/em_plugin.dart';
import '../generated/catalog.dart';
import '../nav_adapter.dart';
import '../ui/em_step_pages.dart';

/// 构建一期默认加载的全部内置插件列表。
/// 第三方插件可通过 `replaces` 或直接替换内置插件的能力而不会触发冲突错误。
List<EmKitPlugin> createBuiltinPlugins(EmKit kit) {
  return [
    BuiltinDialogPlugin(kit),
    BuiltinLocationPlugin(kit),
    BuiltinCardPlugin(kit),
    BuiltinMediaPlugin(kit),
    BuiltinFilePlugin(kit),
    BuiltinVoicePlugin(kit),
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
        final confirmed = await showDialog<bool>(
          context: ctx,
          builder: (dialogCtx) => AlertDialog(
            title: Text(input.title),
            content: input.message != null ? Text(input.message!) : null,
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(true),
                style: input.destructive
                    ? TextButton.styleFrom(foregroundColor: Colors.red)
                    : null,
                child: Text(input.confirmText ?? '确定'),
              ),
            ],
          ),
        );
        return DialogConfirmOutput(confirmed: confirmed ?? false);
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
    // 位置选择：打开示例位置页；无导航时返回北京天安门示例坐标（GCJ-02）
    api.registerOp(Ops.locationPick, (void _) async {
      final adapter = _kit.navAdapter;
      if (adapter != null) {
        final res = await adapter.push<Location>(const EmLocationExamplePage());
        if (res.isOk) {
          return LocationPickOutput(location: res.value);
        }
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

    // 图片气泡渲染器
    api.registerMessageRenderer(MessageTypeIds.image, (context, message) {
      final att = message.attachment;
      final localPath = att?.localPath;
      final remoteUrl = att?.thumbnailUrl ?? att?.remoteUrl;
      Widget preview;
      if (localPath != null &&
          localPath.isNotEmpty &&
          File(localPath).existsSync()) {
        preview = Image.file(File(localPath), width: 160, height: 160, fit: BoxFit.cover);
      } else if (remoteUrl != null && remoteUrl.isNotEmpty) {
        preview = Image.network(
          remoteUrl,
          width: 160,
          height: 160,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _mediaPlaceholder(Icons.broken_image, '图片加载失败'),
        );
      } else {
        preview = _mediaPlaceholder(Icons.image, att?.fileName ?? '[图片]');
      }
      return ClipRRect(borderRadius: BorderRadius.circular(8), child: preview);
    });

    // 视频气泡渲染器
    api.registerMessageRenderer(MessageTypeIds.video, (context, message) {
      final att = message.attachment;
      final sec = ((att?.durationMs ?? 0) / 1000).ceil();
      return _mediaPlaceholder(
        Icons.play_circle_outline,
        '视频${sec > 0 ? ' ${sec}s' : ''}',
      );
    });
  }

  Widget _mediaPlaceholder(IconData icon, String label) {
    return Container(
      width: 160,
      height: 100,
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: Colors.grey.shade700),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        ],
      ),
    );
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

    api.registerMessageRenderer(MessageTypeIds.file, (context, message) {
      final att = message.attachment;
      final sizeKb = ((att?.sizeBytes ?? 0) / 1024).toStringAsFixed(1);
      return Container(
        width: 210,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            const Icon(Icons.insert_drive_file, color: Colors.blueGrey, size: 28),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    att?.fileName ?? '文件',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  Text(
                    '$sizeKb KB',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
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

    api.registerMessageRenderer(MessageTypeIds.voice, (context, message) {
      final sec = ((message.attachment?.durationMs ?? 1000) / 1000).ceil();
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.graphic_eq, size: 18),
          const SizedBox(width: 6),
          Text('$sec"'),
        ],
      );
    });
  }
}
