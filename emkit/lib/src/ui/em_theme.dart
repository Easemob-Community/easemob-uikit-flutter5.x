import 'package:flutter/material.dart';

/// 环信 UIKit 5.x 统一设计规范色板（严格对齐 design/uikit-design.html）。
class EmColors {
  EmColors._();

  /// 翡翠绿品牌主色 (--s-brand)
  static const Color brand = Color(0xFF0E8A78);

  /// 翡翠绿浅色强调底 (--accent-soft)
  static const Color brandSoft = Color(0xFFD9ECE8);

  /// 浅灰绿页面背景 (--s-bg)
  static const Color background = Color(0xFFF2F5F4);

  /// 纯白卡片与导航栏底色 (--s-surface)
  static const Color surface = Color(0xFFFFFFFF);

  /// 柔和浅绿输入/置顶底色 (--s-soft)
  static const Color soft = Color(0xFFEDF3F1);

  /// 深绿黑正文主文字 (--s-ink)
  static const Color ink = Color(0xFF16201E);

  /// 辅助灰文字 (--s-muted)
  static const Color muted = Color(0xFF7E8C88);

  /// 浅灰分割线 (--s-line)
  static const Color line = Color(0xFFE4E9E7);

  /// 未读红点与危险操作红 (--s-badge / --danger)
  static const Color badge = Color(0xFFE5484D);

  /// 琥珀色（新的朋友入口/头像色板）
  static const Color amber = Color(0xFFC97A16);

  /// 靛蓝色（群聊入口/头像色板）
  static const Color indigo = Color(0xFF4A5BB5);

  /// 玫瑰色（头像色板）
  static const Color rose = Color(0xFFC2486A);

  /// 设计稿四组确定性头像底色
  static const List<Color> avatarPalette = [
    brand,
    indigo,
    amber,
    rose,
  ];
}

/// 环信 UIKit 5.x 主题构建工具。
class EmTheme {
  EmTheme._();

  /// 构建标准浅色翡翠绿 ThemeData，供 UIKit 与 Demo 复用。
  static ThemeData lightTheme() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: EmColors.brand,
      primary: EmColors.brand,
      onPrimary: Colors.white,
      secondary: EmColors.brand,
      surface: EmColors.surface,
      error: EmColors.badge,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: EmColors.background,
      dividerColor: EmColors.line,
      appBarTheme: const AppBarTheme(
        backgroundColor: EmColors.surface,
        foregroundColor: EmColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: EmColors.ink,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: IconThemeData(color: EmColors.ink),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: EmColors.brand,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: EmColors.brand,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: EmColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: EmColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
    );
  }
}

/// 设计稿风格圆角彩色头像组件：支持确定性首字母彩色底与远端头像加载。
class EmAvatar extends StatelessWidget {
  /// 展示名称（取首字符作为占位文字）
  final String name;

  /// 用于计算确定性配色的种子（默认使用 name）
  final String? seed;

  /// 可选远端头像 URL
  final String? avatarUrl;

  /// 是否为群聊头像（默认靛蓝底或群图标）
  final bool isGroup;

  /// 头像宽高尺寸
  final double size;

  /// 圆角半径（设计稿为圆角矩形，默认 12）
  final double borderRadius;

  /// 首字母字号
  final double? fontSize;

  const EmAvatar({
    super.key,
    required this.name,
    this.seed,
    this.avatarUrl,
    this.isGroup = false,
    this.size = 44,
    this.borderRadius = 12,
    this.fontSize,
  });

  /// 根据种子计算确定性头像背景色
  Color _resolveColor() {
    if (isGroup) return EmColors.indigo;
    final key = seed ?? name;
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return EmColors.avatarPalette[hash % EmColors.avatarPalette.length];
  }

  /// 提取头像展示首字母
  String _initial() {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bg = _resolveColor();
    final effectiveFontSize = fontSize ?? (size * 0.4).clamp(12.0, 26.0);
    final hasUrl = avatarUrl != null && avatarUrl!.trim().isNotEmpty;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: size,
        height: size,
        color: bg,
        alignment: Alignment.center,
        child: hasUrl
            ? Image.network(
                avatarUrl!.trim(),
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildFallback(effectiveFontSize),
              )
            : _buildFallback(effectiveFontSize),
      ),
    );
  }

  Widget _buildFallback(double effectiveFontSize) {
    if (isGroup && name.trim().isEmpty) {
      return Icon(Icons.group, color: Colors.white, size: size * 0.52);
    }
    return Text(
      _initial(),
      style: TextStyle(
        color: Colors.white,
        fontSize: effectiveFontSize,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

/// 设计稿风格圆角搜索框。
class EmSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Key? fieldKey;

  const EmSearchBar({
    super.key,
    required this.controller,
    this.hintText = '搜索',
    this.onChanged,
    this.onSubmitted,
    this.fieldKey,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: EmColors.soft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: TextField(
        key: fieldKey,
        controller: controller,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 14, color: EmColors.ink),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(fontSize: 14, color: EmColors.muted),
          prefixIcon: const Icon(Icons.search, size: 18, color: EmColors.muted),
          suffixIcon: controller.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close, size: 16, color: EmColors.muted),
                  onPressed: () {
                    controller.clear();
                    onChanged?.call('');
                  },
                )
              : null,
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 9),
        ),
      ),
    );
  }
}

/// 未读数红点徽章（支持免打扰灰色样式与 99+ 上限）。
class EmUnreadBadge extends StatelessWidget {
  final int count;
  final bool muted;

  const EmUnreadBadge({
    super.key,
    required this.count,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final label = count > 99 ? '99+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: muted ? EmColors.muted : EmColors.badge,
        borderRadius: BorderRadius.circular(9),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          height: 1.1,
        ),
      ),
    );
  }
}

/// 格式化毫秒时间戳为会话列表展示时间（当天 HH:mm、昨天、更早 MM/dd）。
String formatEmTimestamp(int? timestampMs) {
  if (timestampMs == null || timestampMs <= 0) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final targetDay = DateTime(dt.year, dt.month, dt.day);
  final diffDays = today.difference(targetDay).inDays;

  String two(int v) => v.toString().padLeft(2, '0');
  if (diffDays == 0) {
    return '${two(dt.hour)}:${two(dt.minute)}';
  }
  if (diffDays == 1) {
    return '昨天';
  }
  return '${two(dt.month)}/${two(dt.day)}';
}

/// 格式化聊天页居中时间分组标签（今天 HH:mm / 昨天 HH:mm / 7天内 星期X HH:mm / 更早 M月d日 HH:mm）。
String formatEmChatGroupTimestamp(int timestampMs, {DateTime? now}) {
  if (timestampMs <= 0) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final targetDay = DateTime(dt.year, dt.month, dt.day);
  final diffDays = today.difference(targetDay).inDays;

  String two(int v) => v.toString().padLeft(2, '0');
  final hm = '${two(dt.hour)}:${two(dt.minute)}';

  if (diffDays == 0) {
    return hm;
  }
  if (diffDays == 1) {
    return '昨天 $hm';
  }
  if (diffDays > 1 && diffDays < 7) {
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    final weekdayLabel = weekdays[dt.weekday - 1];
    return '$weekdayLabel $hm';
  }
  return '${dt.month}月${dt.day}日 $hm';
}

/// 格式化文件字节大小为可读文本（B / KB / M）。
String formatEmFileSize(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024.0 * 1024.0)).toStringAsFixed(1)} M';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024.0).toStringAsFixed(1)} KB';
  }
  final safeBytes = bytes > 0 ? bytes : 1;
  return '$safeBytes B';
}

/// 统一风格的二次确认弹窗工具（确保删除/退群/解散等危险操作必须二次确认）。
Future<bool> showEmConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = '确定',
  String cancelText = '取消',
  bool destructive = false,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: EmColors.ink,
        ),
      ),
      content: Text(
        message,
        style: const TextStyle(fontSize: 14, color: EmColors.muted),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(false),
          child: Text(cancelText, style: const TextStyle(color: EmColors.muted)),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(true),
          style: TextButton.styleFrom(
            foregroundColor: destructive ? EmColors.badge : EmColors.brand,
          ),
          child: Text(
            confirmText,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
