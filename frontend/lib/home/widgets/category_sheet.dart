// KO: 거래 품목의 카테고리 선택 시트를 표시하고 확정한 카테고리를 편집기에 돌려준다. | EN: Shows the item category picker and returns the confirmed category to the transaction editor.

import 'package:flutter/material.dart';

import '../../design_system/app_icon.dart';
import '../../design_system/category_icon.dart';
import '../../design_system/page_indicator.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

export '../../design_system/category_icon.dart' show ItemCategory;

class CategorySheet extends StatefulWidget {
  const CategorySheet({super.key, required this.itemName, this.selected});

  final String itemName;
  final ItemCategory? selected;

  static Future<ItemCategory?> show(
    BuildContext context, {
    required String itemName,
    ItemCategory? selected,
  }) => showModalBottomSheet<ItemCategory>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.transparent,
    builder: (_) => CategorySheet(itemName: itemName, selected: selected),
  );

  @override
  State<CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<CategorySheet> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final tileHeight = 82.0 + 18 * (textScale - 1).clamp(0.0, double.infinity);
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return Material(
      key: const Key('category-sheet'),
      color: AppTokens.background,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 489 + (bottom < 34 ? 34 : bottom) + 4 * (tileHeight - 82),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            bottom < 34 ? 44 : bottom + 10,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTokens.borderSubtle,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                widget.itemName.trim().isEmpty
                    ? 'Category for this item'
                    : 'Category for “${widget.itemName.trim()}”',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.heading3,
              ),
              const SizedBox(height: 2),
              Text(
                'What was bought, not where',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppTokens.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: PageView(
                  key: const Key('category-pager'),
                  onPageChanged: (page) => setState(() => _page = page),
                  children: [
                    _grid(ItemCategory.values.take(12).toList(), tileHeight),
                    _grid(ItemCategory.values.skip(12).toList(), tileHeight),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: AppPageIndicator(
                  count: 2,
                  activeIndex: _page,
                  color: AppTokens.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _grid(List<ItemCategory> categories, double tileHeight) =>
      LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: constraints.maxWidth.clamp(0, 346),
            child: GridView.builder(
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisExtent: tileHeight,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: categories.length,
              itemBuilder: (context, index) {
                final category = categories[index];
                final selected = widget.selected == category;
                return Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 110,
                    height: tileHeight,
                    child: Semantics(
                      button: true,
                      selected: selected,
                      child: Material(
                        color: selected
                            ? AppTokens.textPrimary
                            : AppTokens.surface,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          key: ValueKey('category-${category.name}'),
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.of(context).pop(category),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppIcon(
                                  category.icon,
                                  color: selected
                                      ? AppTokens.textInverse
                                      : AppTokens.textPrimary,
                                ),
                                const SizedBox(height: 8),
                                Flexible(
                                  child: Text(
                                    category.label,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        (selected
                                                ? AppTypography.bodyMediumStrong
                                                : AppTypography.bodyMedium)
                                            .copyWith(
                                              height: 18 / 14,
                                              color: selected
                                                  ? AppTokens.textInverse
                                                  : AppPalette.neutral600,
                                            ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
}
