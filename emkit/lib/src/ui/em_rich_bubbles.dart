import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_kit.dart';
import '../generated/catalog.dart';
import 'em_theme.dart';

/// 判断本地附件路径是否有效且文件真实存在。
bool _hasValidLocalFile(String? localPath) {
  if (localPath == null || localPath.trim().isEmpty) return false;
  return File(localPath).existsSync();
}

/// 按 messageId 或 localId 从进度表中读取当前消息的百分比（0..100）。
int? _lookupProgress(Map<String, int> progressMap, Message message) {
  final byId = progressMap[message.messageId];
  if (byId != null) return byId;
  final localId = message.localId;
  if (localId.isNotEmpty) {
    return progressMap[localId];
  }
  return null;
}

/// 纯净圆角图片气泡（无外层绿/白框，按原始宽高比自适应展示，支持发送上传与接收下载实时进度遮罩）。
class EmImageBubble extends StatelessWidget {
  /// 当前图片消息模型
  final Message message;

  /// Kit 实例（可选，默认使用 EmKit.instance 监听上传/下载进度）
  final EmKit? kit;

  const EmImageBubble({super.key, required this.message, this.kit});

  /// 根据图片原始宽高计算合理的展示尺寸（限制在 100~210 区间内）
  Size _resolveDisplaySize(Attachment? att) {
    final w = att?.width ?? 0;
    final h = att?.height ?? 0;
    if (w <= 0 || h <= 0) {
      return const Size(168, 168);
    }
    const maxEdge = 210.0;
    const minEdge = 100.0;
    final ratio = w / h;
    double targetW;
    double targetH;
    if (ratio >= 1) {
      targetW = maxEdge;
      targetH = (maxEdge / ratio).clamp(minEdge, maxEdge);
    } else {
      targetH = maxEdge;
      targetW = (maxEdge * ratio).clamp(minEdge, maxEdge);
    }
    return Size(targetW, targetH);
  }

  /// 构建图片加载失败或无图时的柔和占位卡片
  Widget _buildPlaceholder(Size size, IconData icon, String label) {
    return Container(
      width: size.width,
      height: size.height,
      color: EmColors.soft,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 30, color: EmColors.muted),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: EmColors.muted),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final att = message.attachment;
    final size = _resolveDisplaySize(att);
    final localPath = att?.localPath;
    final remoteUrl = (att?.thumbnailUrl?.isNotEmpty ?? false)
        ? att!.thumbnailUrl
        : att?.remoteUrl;

    // 优先展示本地有效文件，其次加载远端缩略图/原图
    final Widget imageWidget;
    if (_hasValidLocalFile(localPath)) {
      imageWidget = Image.file(
        File(localPath!),
        width: size.width,
        height: size.height,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            _buildPlaceholder(size, Icons.broken_image_outlined, '图片加载失败'),
      );
    } else if (remoteUrl != null && remoteUrl.trim().isNotEmpty) {
      imageWidget = Image.network(
        remoteUrl.trim(),
        width: size.width,
        height: size.height,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            _buildPlaceholder(size, Icons.broken_image_outlined, '图片加载失败'),
      );
    } else {
      imageWidget = _buildPlaceholder(
        size,
        Icons.image_outlined,
        att?.fileName ?? '[图片]',
      );
    }

    final resolvedKit = kit ?? EmKit.instance;

    // 纯净圆角卡片 + 极细描边防止白底图片融入聊天背景；同时监听上传/下载实时进度
    return ListenableBuilder(
      listenable: Listenable.merge([
        resolvedKit.attachmentUploadProgress,
        resolvedKit.attachmentDownloadProgress,
      ]),
      builder: (context, _) {
        final uploadPct =
            _lookupProgress(resolvedKit.attachmentUploadProgress.value, message);
        final downloadPct = _lookupProgress(
          resolvedKit.attachmentDownloadProgress.value,
          message,
        );
        final activePct = uploadPct ?? downloadPct;
        final progressLabel = uploadPct != null
            ? '上传中 ${uploadPct.clamp(0, 100)}%'
            : (downloadPct != null
                ? '下载中 ${downloadPct.clamp(0, 100)}%'
                : null);

        return Container(
          key: Key('em_image_bubble_${message.messageId}'),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: EmColors.line, width: 0.6),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11.4),
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  imageWidget,
                  // 上传或下载进行中时叠加半透明深色进度浮层
                  if (activePct != null && progressLabel != null)
                    Container(
                      key: Key('em_image_progress_${message.messageId}'),
                      color: Colors.black.withValues(alpha: 0.45),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 34,
                            height: 34,
                            child: CircularProgressIndicator(
                              value: activePct.clamp(0, 100) / 100.0,
                              strokeWidth: 2.6,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.28),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            progressLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 视频气泡中央浮层状态枚举（支持上传中、下载中、待下载与已就绪播放）。
enum EmVideoOverlayState {
  /// 已就绪（发送方已上传或本地已存在视频文件）：显示播放按钮
  readyToPlay,

  /// 接收方尚未下载到本地：显示下载按钮
  needDownload,

  /// 发送方正在上传：显示环形进度条与百分比
  uploading,

  /// 接收方正在下载：显示环形进度条与百分比
  downloading,
}

/// 微信风格视频三态气泡：圆角封面图 + 底部渐变 + 右下角 M:SS 时长 + 中央播放/下载/环形进度三态。
class EmVideoBubble extends StatelessWidget {
  /// 当前视频消息模型
  final Message message;

  /// Kit 实例（用于监听下载进度与触发下载/反馈）
  final EmKit kit;

  const EmVideoBubble({
    super.key,
    required this.message,
    required this.kit,
  });

  /// 格式化视频时长为 M:SS（如 0:05、1:23）
  static String formatDuration(int? durationMs) {
    final totalSec = math.max(1, ((durationMs ?? 1000) / 1000).round());
    final minutes = totalSec ~/ 60;
    final seconds = totalSec % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  /// 构建视频封面图（支持本地封面路径或远端封面 URL，缺失时回退深色底纹）
  Widget _buildCover(Attachment? att) {
    final thumb = att?.thumbnailUrl?.trim();
    if (thumb != null && thumb.isNotEmpty) {
      if (thumb.startsWith('http://') || thumb.startsWith('https://')) {
        return Image.network(
          thumb,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackCover(),
        );
      }
      if (File(thumb).existsSync()) {
        return Image.file(
          File(thumb),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackCover(),
        );
      }
    }
    return _buildFallbackCover();
  }

  /// 无封面时的深色微渐变底纹
  Widget _buildFallbackCover() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF263330), Color(0xFF161F1D)],
        ),
      ),
    );
  }

  /// 点击视频气泡：未下载时触发附件下载，已就绪时发出播放反馈事件
  void _handleTap(EmVideoOverlayState state) {
    switch (state) {
      case EmVideoOverlayState.needDownload:
        unawaited(
          kit.downloadAttachmentWithProgress(message).catchError((_) => ''),
        );
      case EmVideoOverlayState.readyToPlay:
        kit.emitFeedback('info', '正在播放视频');
      case EmVideoOverlayState.uploading:
      case EmVideoOverlayState.downloading:
        // 上传或下载进行中点击不重复触发
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final att = message.attachment;
    final isOutgoing = message.direction == MessageDirection.send;
    final hasLocal = _hasValidLocalFile(att?.localPath);
    final durationText = formatDuration(att?.durationMs);

    return ListenableBuilder(
      listenable: Listenable.merge([
        kit.attachmentUploadProgress,
        kit.attachmentDownloadProgress,
      ]),
      builder: (context, _) {
        final uploadPct =
            _lookupProgress(kit.attachmentUploadProgress.value, message);
        final downloadPct =
            _lookupProgress(kit.attachmentDownloadProgress.value, message);
        final activePct = uploadPct ?? downloadPct;
        // 状态优先级：上传中 / 下载中 > 已就绪（发送方或本地已存在） > 待下载
        final EmVideoOverlayState state;
        if (uploadPct != null) {
          state = EmVideoOverlayState.uploading;
        } else if (downloadPct != null) {
          state = EmVideoOverlayState.downloading;
        } else if (isOutgoing || hasLocal) {
          state = EmVideoOverlayState.readyToPlay;
        } else {
          state = EmVideoOverlayState.needDownload;
        }

        return GestureDetector(
          key: Key('em_video_bubble_${message.messageId}'),
          onTap: () => _handleTap(state),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 196,
              height: 152,
              color: const Color(0xFF1A2220),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 底层：视频封面图
                  _buildCover(att),
                  // 底部半透明渐变遮罩，保证右下角白色时长清晰可读
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.55, 1.0],
                        colors: [Colors.transparent, Color(0x8C000000)],
                      ),
                    ),
                  ),
                  // 中央 48×48 圆形浮层（播放 / 下载 / 上传或下载环形进度）
                  Center(
                    child: _buildCenterOverlay(state, activePct ?? 0),
                  ),
                  // 右下角格式化时长标签
                  Positioned(
                    right: 8,
                    bottom: 6,
                    child: Text(
                      durationText,
                      key: Key('em_video_duration_${message.messageId}'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 构建中央圆形浮层（播放 / 下载 / 上传或下载环形进度条 + 百分比）
  Widget _buildCenterOverlay(EmVideoOverlayState state, int progress) {
    final clampedPct = progress.clamp(0, 100);
    final isTransferring = state == EmVideoOverlayState.uploading ||
        state == EmVideoOverlayState.downloading;
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.38),
        shape: BoxShape.circle,
        border: isTransferring
            ? null
            : Border.all(
                color: Colors.white.withValues(alpha: 0.92),
                width: 1.6,
              ),
      ),
      alignment: Alignment.center,
      child: switch (state) {
        EmVideoOverlayState.readyToPlay => Icon(
            Icons.play_arrow_rounded,
            key: Key('em_video_play_${message.messageId}'),
            color: Colors.white,
            size: 28,
          ),
        EmVideoOverlayState.needDownload => Icon(
            Icons.arrow_downward_rounded,
            key: Key('em_video_download_${message.messageId}'),
            color: Colors.white,
            size: 24,
          ),
        EmVideoOverlayState.uploading ||
        EmVideoOverlayState.downloading => Stack(
            key: Key('em_video_progress_${message.messageId}'),
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: CircularProgressIndicator(
                  value: clampedPct / 100.0,
                  strokeWidth: 2.8,
                  backgroundColor: Colors.white.withValues(alpha: 0.28),
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
              Text(
                '$clampedPct%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
      },
    );
  }
}

/// 微信风格纯白圆角文件卡片：左侧 2 行文件名 + 大小/状态 + 下载进度条，右侧按后缀着色文档图标。
class EmFileBubble extends StatelessWidget {
  /// 当前文件消息模型
  final Message message;

  /// Kit 实例（用于监听下载进度与触发下载）
  final EmKit kit;

  const EmFileBubble({
    super.key,
    required this.message,
    required this.kit,
  });

  /// 根据文件扩展名返回对应的图标背景色与图标样式（对齐 iOS v0.2.2 配色规范）
  static (Color, IconData) resolveFileIconStyle(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    final ext = (dotIndex >= 0 && dotIndex < fileName.length - 1)
        ? fileName.substring(dotIndex + 1).toLowerCase()
        : '';
    switch (ext) {
      case 'mp3':
      case 'm4a':
      case 'wav':
      case 'aac':
        return (const Color(0xFF5C6B91), Icons.graphic_eq_rounded);
      case 'pdf':
        return (const Color(0xFFD64F4F), Icons.picture_as_pdf_rounded);
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return (const Color(0xFFC97A16), Icons.folder_zip_rounded);
      case 'md':
      case 'txt':
      case 'json':
      case 'swift':
      case 'ts':
      case 'kt':
      case 'dart':
        return (const Color(0xFF0E8A78), Icons.description_rounded);
      default:
        return (const Color(0xFF4A5BB5), Icons.insert_drive_file_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final att = message.attachment;
    final fileName =
        (att?.fileName?.isNotEmpty ?? false) ? att!.fileName! : '未知文件';
    final sizeText = formatEmFileSize(att?.sizeBytes ?? 0);
    final isOutgoing = message.direction == MessageDirection.send;
    final hasLocal = _hasValidLocalFile(att?.localPath);
    final (iconBg, iconData) = resolveFileIconStyle(fileName);

    return ListenableBuilder(
      listenable: Listenable.merge([
        kit.attachmentUploadProgress,
        kit.attachmentDownloadProgress,
      ]),
      builder: (context, _) {
        final uploadPct =
            _lookupProgress(kit.attachmentUploadProgress.value, message);
        final downloadPct =
            _lookupProgress(kit.attachmentDownloadProgress.value, message);

        // 严格区分收发方文案与进度条：
        // 发送方：上传中 xx% / 已上传；接收方：点击下载 / 下载中 xx% / 已下载
        final String metaText;
        final int? activeProgressPct;
        if (isOutgoing) {
          if (uploadPct != null) {
            final pct = uploadPct.clamp(0, 100);
            metaText = '$sizeText · 上传中 $pct%';
            activeProgressPct = pct;
          } else {
            metaText = '$sizeText · 已上传';
            activeProgressPct = null;
          }
        } else {
          if (downloadPct != null) {
            final pct = downloadPct.clamp(0, 100);
            metaText = '$sizeText · 下载中 $pct%';
            activeProgressPct = pct;
          } else if (hasLocal) {
            metaText = '$sizeText · 已下载';
            activeProgressPct = null;
          } else {
            metaText = '$sizeText · 点击下载';
            activeProgressPct = null;
          }
        }

        return GestureDetector(
          key: Key('em_file_bubble_${message.messageId}'),
          onTap: () {
            if (activeProgressPct != null) return;
            if (!isOutgoing && !hasLocal) {
              unawaited(
                kit.downloadAttachmentWithProgress(message).catchError((_) => ''),
              );
            } else {
              kit.emitFeedback('info', '已打开文件：$fileName');
            }
          },
          child: Container(
            width: 236,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: EmColors.line, width: 0.8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 左侧：2 行文件名 + 大小/状态 + 可选上传/下载进度条
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        fileName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          color: EmColors.ink,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        metaText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: EmColors.muted,
                        ),
                      ),
                      if (activeProgressPct != null) ...[
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            key: Key('em_file_progress_${message.messageId}'),
                            value: activeProgressPct / 100.0,
                            minHeight: 3,
                            backgroundColor: EmColors.line,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              EmColors.brand,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                // 右侧：按文件后缀着色的圆角文档图标盒子
                Container(
                  key: Key('em_file_icon_${message.messageId}'),
                  width: 42,
                  height: 48,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Icon(iconData, color: Colors.white, size: 22),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 微信风格语音条：按时长弹性宽度 + CustomPainter 三道声波弧线（播放时 1→2→3 逐级律动）+ 秒数/上传下载实时进度标签。
class EmVoiceBubble extends StatefulWidget {
  /// 当前语音消息模型
  final Message message;

  /// Kit 实例（可选，默认使用 EmKit.instance 监听上传/下载进度）
  final EmKit? kit;

  const EmVoiceBubble({super.key, required this.message, this.kit});

  /// 根据语音时长（秒）计算弹性气泡内容宽度（最小 68，最大 176）
  static double computeContentWidth(int seconds) {
    final clamped = seconds.clamp(1, 60);
    return 68.0 + (clamped - 1) * 1.8;
  }

  @override
  State<EmVoiceBubble> createState() => _EmVoiceBubbleState();
}

class _EmVoiceBubbleState extends State<EmVoiceBubble> {
  // 是否处于播放中状态
  bool _isPlaying = false;
  // 当前展示的声波层级（1 / 2 / 3，静止时为 3）
  int _waveStep = 3;
  // 驱动声波 1→2→3 律动的周期定时器
  Timer? _waveTimer;
  // 达到语音时长后自动停止播放的定时器
  Timer? _stopTimer;

  /// 点击语音条：切换播放与停止状态
  void _togglePlay() {
    if (_isPlaying) {
      _stopPlaying();
      return;
    }
    final sec = math.max(
      1,
      ((widget.message.attachment?.durationMs ?? 1000) / 1000).ceil(),
    );
    setState(() {
      _isPlaying = true;
      _waveStep = 1;
    });
    _waveTimer?.cancel();
    _waveTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (!mounted) return;
      setState(() {
        _waveStep = (_waveStep % 3) + 1;
      });
    });
    _stopTimer?.cancel();
    _stopTimer = Timer(Duration(seconds: sec), () {
      if (mounted) {
        _stopPlaying();
      }
    });
  }

  /// 停止语音声波律动并恢复全部三道静止态
  void _stopPlaying() {
    _waveTimer?.cancel();
    _waveTimer = null;
    _stopTimer?.cancel();
    _stopTimer = null;
    if (mounted) {
      setState(() {
        _isPlaying = false;
        _waveStep = 3;
      });
    }
  }

  @override
  void dispose() {
    _waveTimer?.cancel();
    _stopTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final resolvedKit = widget.kit ?? EmKit.instance;
    final isOutgoing = widget.message.direction == MessageDirection.send;
    final sec = math.max(
      1,
      ((widget.message.attachment?.durationMs ?? 1000) / 1000).ceil(),
    );
    // 发送方翡翠绿气泡上使用白色前景，接收方纯白气泡上使用墨色前景
    final fgColor = isOutgoing ? Colors.white : EmColors.ink;
    final baseWidth = EmVoiceBubble.computeContentWidth(sec);

    return ListenableBuilder(
      listenable: Listenable.merge([
        resolvedKit.attachmentUploadProgress,
        resolvedKit.attachmentDownloadProgress,
      ]),
      builder: (context, _) {
        final uploadPct = _lookupProgress(
          resolvedKit.attachmentUploadProgress.value,
          widget.message,
        );
        final downloadPct = _lookupProgress(
          resolvedKit.attachmentDownloadProgress.value,
          widget.message,
        );
        final isBusy = uploadPct != null || downloadPct != null;
        // 上传或下载中展示实时百分比，空闲态展示语音秒数
        final String labelText;
        if (uploadPct != null) {
          labelText = '上传中 ${uploadPct.clamp(0, 100)}%';
        } else if (downloadPct != null) {
          labelText = '下载中 ${downloadPct.clamp(0, 100)}%';
        } else {
          labelText = '$sec"';
        }
        // 上传/下载提示文案较长时保障最小宽度不截断
        final contentWidth = isBusy ? math.max(baseWidth, 114.0) : baseWidth;

        final waveWidget = SizedBox(
          width: 18,
          height: 18,
          child: CustomPaint(
            key: Key('em_voice_wave_${widget.message.messageId}'),
            painter: EmVoiceWavePainter(
              color: fgColor,
              isOutgoing: isOutgoing,
              activeStep: _waveStep,
            ),
          ),
        );

        final durationWidget = Text(
          labelText,
          key: isBusy
              ? Key('em_voice_progress_${widget.message.messageId}')
              : null,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: fgColor,
            fontSize: isBusy ? 12.5 : 14,
            fontWeight: FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );

        return GestureDetector(
          key: Key('em_voice_bubble_${widget.message.messageId}'),
          behavior: HitTestBehavior.opaque,
          onTap: isBusy ? null : _togglePlay,
          child: SizedBox(
            width: contentWidth,
            child: Row(
              mainAxisAlignment:
                  isOutgoing ? MainAxisAlignment.end : MainAxisAlignment.start,
              children: isOutgoing
                  ? [
                      Flexible(child: durationWidget),
                      const SizedBox(width: 8),
                      waveWidget,
                    ]
                  : [
                      waveWidget,
                      const SizedBox(width: 8),
                      Flexible(child: durationWidget),
                    ],
            ),
          ),
        );
      },
    );
  }
}

/// 三道声波弧线 CustomPainter（发送方开口朝左、接收方开口朝右，支持 1→2→3 逐级律动）。
class EmVoiceWavePainter extends CustomPainter {
  /// 声波线条颜色
  final Color color;

  /// 是否为发送方消息（true 开口朝左，false 开口朝右）
  final bool isOutgoing;

  /// 当前激活的声波道数（1、2 或 3）
  final int activeStep;

  const EmVoiceWavePainter({
    required this.color,
    required this.isOutgoing,
    required this.activeStep,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    // 声波圆心：发送方靠右（向左扩散），接收方靠左（向右扩散）
    final originX = isOutgoing ? size.width - 2.5 : 2.5;
    final origin = Offset(originX, centerY);

    // 第 1 道：最内层实心小点（activeStep >= 1 时点亮）
    final dotPaint = Paint()
      ..color = activeStep >= 1 ? color : color.withValues(alpha: 0.25)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(origin, 1.8, dotPaint);

    // 第 2、3 道：同心圆弧（发送方角度 centered at pi，接收方 centered at 0）
    final baseAngle = isOutgoing ? math.pi : 0.0;
    const sweepAngle = math.pi / 2.2;
    final startAngle = baseAngle - sweepAngle / 2;

    final radii = [6.2, 10.6];
    for (var i = 0; i < radii.length; i++) {
      final stepIndex = i + 2;
      final isActive = activeStep >= stepIndex;
      final arcPaint = Paint()
        ..color = isActive ? color : color.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round;
      final rect = Rect.fromCircle(center: origin, radius: radii[i]);
      canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);
    }
  }

  @override
  bool shouldRepaint(covariant EmVoiceWavePainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.isOutgoing != isOutgoing ||
        oldDelegate.activeStep != activeStep;
  }
}
