import 'package:flutter/material.dart' hide ConnectionState;

import '../core/em_action.dart';

/// 聊天页输入框加号扩展面板：分页网格组件。
/// 默认每行 4 个、每页 2 行（每页 8 个），超出自动分页并显示底部指示点。
class EmComposerPlusGrid extends StatefulWidget {
  /// 要展示的动作列表（已通过 ActionListIds.composerPlus 过滤）
  final List<EmAction> actions;

  /// 每行显示的列数，默认 4
  final int columns;

  /// 每页显示的行数，默认 2
  final int rows;

  /// 面板整体高度
  final double height;

  const EmComposerPlusGrid({
    super.key,
    required this.actions,
    this.columns = 4,
    this.rows = 2,
    this.height = 220,
  });

  @override
  State<EmComposerPlusGrid> createState() => _EmComposerPlusGridState();
}

class _EmComposerPlusGridState extends State<EmComposerPlusGrid> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pageSize = widget.columns * widget.rows;
    final pageCount =
        widget.actions.isEmpty ? 1 : (widget.actions.length / pageSize).ceil();

    return Container(
      key: const Key('em_composer_plus_grid'),
      height: widget.height,
      color: Colors.grey.shade100,
      child: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: pageCount,
              onPageChanged: (index) => setState(() => _currentPage = index),
              itemBuilder: (context, pageIndex) {
                final start = pageIndex * pageSize;
                final end = (start + pageSize).clamp(0, widget.actions.length);
                final pageItems = widget.actions.sublist(start, end);
                return LayoutBuilder(
                  builder: (context, constraints) {
                    const hPad = 16.0;
                    const vPad = 12.0;
                    const spacing = 10.0;
                    final itemWidth =
                        (constraints.maxWidth - hPad * 2 - spacing * (widget.columns - 1)) /
                            widget.columns;
                    final itemHeight =
                        (constraints.maxHeight - vPad * 2 - spacing * (widget.rows - 1)) /
                            widget.rows;
                    final ratio = (itemWidth > 0 && itemHeight > 0)
                        ? itemWidth / itemHeight
                        : 1.0;
                    return GridView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: hPad,
                        vertical: vPad,
                      ),
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: widget.columns,
                        mainAxisSpacing: spacing,
                        crossAxisSpacing: spacing,
                        childAspectRatio: ratio,
                      ),
                      itemCount: pageItems.length,
                      itemBuilder: (context, idx) {
                        final action = pageItems[idx];
                        return InkWell(
                          key: Key('em_plus_action_${action.id}'),
                          borderRadius: BorderRadius.circular(12),
                          onTap: action.style == EmActionStyle.disabled
                              ? null
                              : () => action.perform(),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  action.icon ?? Icons.extension,
                                  color: action.style == EmActionStyle.destructive
                                      ? Colors.red
                                      : Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                action.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
          // 多页时展示分页圆点指示器
          if (pageCount > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  pageCount,
                  (i) => Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _currentPage
                          ? Theme.of(context).colorScheme.primary
                          : Colors.grey.shade400,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
