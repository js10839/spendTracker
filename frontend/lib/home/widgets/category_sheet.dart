import 'package:flutter/material.dart';

import '../../design_system/app_icon.dart';
import '../../design_system/page_indicator.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// UI 미리보기 전용 목록. 서버 카테고리 ID를 생성하거나 저장하지 않는다.
enum ItemCategory {
  grocery('Grocery', AppIconData.shoppingCart1),
  dining('Dining', AppIconData.forkSpoon),
  living('Living', AppIconData.home3),
  electronics('Electronics', AppIconData.laptopCharging),
  fashion('Fashion', AppIconData.shoppingBagHandBag2),
  transport('Transport', AppIconData.schoolBusSide),
  subscription('Subscription', AppIconData.subscriptionCashflow),
  bills('Utilities·Bills', AppIconData.bill4),
  health('Health', AppIconData.healthCare2),
  entertainment('Entertainment', AppIconData.filmSlate),
  travel('Travel', AppIconData.earthAirplane),
  education('Education', AppIconData.graduationCap),
  coffee('Coffee', AppIconData.coffeeTakeawayCup),
  gifts('Gifts', AppIconData.gift),
  pets('Pets', AppIconData.petPaw),
  kids('Kids', AppIconData.balloon),
  beauty('Beauty', AppIconData.paintbrush2),
  hobbies('Hobbies', AppIconData.paintPalette),
  drinks('Drinks', AppIconData.beerPitch),
  smoking('Smoking', AppIconData.smokingArea),
  refund('Refund', AppIconData.return2),
  etc('Etc', AppIconData.horizontalMenuCircle);

  const ItemCategory(this.label, this.icon);
  final String label;
  final AppIconData icon;

  static ItemCategory? fromLabel(String? label) {
    if (label == 'Food') return grocery;
    if (label == 'Bills') return bills;
    if (label == 'Utilities & Bills') return bills;
    for (final category in values) {
      if (category.label == label) return category;
    }
    return null;
  }
}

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
                                Text(
                                  category.label,
                                  textAlign: TextAlign.center,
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
