// KO: 선택 날짜의 지출 요약과 펼쳐지는 거래·품목·메모를 표시하고 행 스와이프 액션을 연결한다. | EN: Renders the selected day's summary, expandable transactions, items, and notes, and exposes swipe actions on transaction rows.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../home_format.dart';
import '../home_transaction_models.dart';

/// 선택한 날짜의 요약과 거래별 품목 및 메모를 표시한다.
class HomeTransactionSection extends StatelessWidget {
  const HomeTransactionSection({
    super.key,
    required this.selectedDate,
    required this.transactions,
    required this.isToday,
    this.noteEditable = true,
    required this.view,
    required this.expanded,
    required this.expandedTransactions,
    required this.onExpand,
    required this.onCollapse,
    required this.onCollapseAll,
    required this.onToggleTransaction,
    required this.onOpenNoteEditor,
    this.onEditTransaction,
    this.onDeleteTransaction,
    this.showSwipeHint = false,
    this.onSwipeHintFinished,
    this.highlightTransactionId,
    this.highlightTransactionKey,
    this.onExpandedLayoutComplete,
    this.onTransactionExpansionComplete,
  });
  final DateTime selectedDate;
  final int view;
  final List<HomeTransactionData> transactions;
  final bool isToday, noteEditable;
  final bool expanded;
  final Set<int> expandedTransactions;
  final VoidCallback onExpand, onCollapse, onCollapseAll;
  final void Function(int index, BuildContext? row) onToggleTransaction;
  final ValueChanged<HomeTransactionData> onOpenNoteEditor;
  final ValueChanged<HomeTransactionData>? onEditTransaction;
  final ValueChanged<HomeTransactionData>? onDeleteTransaction;
  final bool showSwipeHint;
  final VoidCallback? onSwipeHintFinished;
  final String? highlightTransactionId;
  final GlobalKey? highlightTransactionKey;
  final VoidCallback? onExpandedLayoutComplete;
  final ValueChanged<BuildContext>? onTransactionExpansionComplete;

  /// 전달받은 거래로 날짜별 지출 요약과 상세 목록을 표시한다.
  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300),
    curve: Curves.easeInOut,
    alignment: Alignment.topCenter,
    onEnd: expanded ? onExpandedLayoutComplete : null,
    child: _buildContent(context),
  );

  /// 접힌 카드와 펼친 카드의 내용을 현재 거래 상태에 맞춰 만든다.
  Widget _buildContent(BuildContext context) {
    final totalCents = transactions.fold<int>(
      0,
      (sum, transaction) => sum + transaction.cents,
    );
    if (!expanded && transactions.isNotEmpty) {
      return _collapsedDaySummary(isToday, totalCents);
    }
    final methodCount = transactions
        .map((transaction) => transaction.method.id)
        .toSet()
        .length;
    final itemCount = transactions.fold<int>(
      0,
      (sum, transaction) => sum + transaction.itemCount,
    );
    return Container(
      key: const Key('home-day-summary'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppTokens.background,
        border: Border.all(color: AppTokens.borderSubtle),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: AppSwipeActionsGroup(
        key: ValueKey(DateUtils.dateOnly(selectedDate)),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const Key('home-day-detail-toggle'),
            onTap: expanded ? onCollapse : onExpand,
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${homeMonths[selectedDate.month - 1]} ${selectedDate.day}',
                          style: AppTypography.bodyLargeStrong,
                        ),
                        const SizedBox(height: 2),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 168),
                          child: Text(
                            '$methodCount payment method${methodCount == 1 ? '' : 's'} · '
                            '$itemCount item${itemCount == 1 ? '' : 's'}',
                            key: const Key('home-day-detail-count'),
                            style: AppTypography.caption.copyWith(
                              color: AppTokens.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  transactions.isEmpty ? '\$0' : formatHomeMoney(totalCents),
                  style: AppTypography.heading3,
                ),
                const SizedBox(width: 8),
                SizedBox(width: 28, height: 28, child: Center(child: RotatedBox(quarterTurns: transactions.isEmpty && !expanded ? 2 : 0, child: const AppChevronDown(key: Key('home-day-detail-chevron'))))),
              ],
            ),
          ),
          for (final (index, transaction) in transactions.indexed) ...[
            const SizedBox(height: 10),
            Divider(
              key: Key('home-day-divider-$index-${transaction.merchant}'),
              height: 1,
              color: AppTokens.borderSubtle,
            ),
            const SizedBox(height: 10),
            if (transaction.id == highlightTransactionId)
              KeyedSubtree(key: highlightTransactionKey, child: _merchant(context, transaction, index))
            else
              _merchant(context, transaction, index),
          ],
        ],
        ),
      ),
    );
  }

  /// 접힌 거래 카드는 보기 모드에 따라 카드 칩이나 간결한 금액 행을 표시한다.
  Widget _collapsedDaySummary(bool isToday, int totalCents) {
    final simple = view == 0;
    final dateLabel = isToday
        ? 'Today · ${homeMonths[selectedDate.month - 1]} ${selectedDate.day}'
        : '${homeMonths[selectedDate.month - 1]} ${selectedDate.day}';
    final amountLabel = formatHomeMoney(totalCents);
    final methods = <String, HomeTransactionMethod>{for (final transaction in transactions) transaction.method.id: transaction.method}.values.toList();
    final chips = <Widget>[
      for (final method in methods.take(2)) AppChip(label: method.name, size: AppChipSize.compact, leadingColor: method.color),
      if (methods.length > 2) AppChip(label: '+${methods.length - 2}', size: AppChipSize.compact),
    ];
    return InkWell(
      onTap: onExpand,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        key: const Key('home-day-summary'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: AppTokens.background,
          border: Border.all(color: AppTokens.borderSubtle),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Builder(
          builder: (context) {
            if (simple) {
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      dateLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(amountLabel, style: AppTypography.heading3),
                  const SizedBox(width: 6),
                  const AppChevronDown(),
                ],
              );
            }
            final dateAndAmount = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateLabel,
                  style: AppTypography.caption.copyWith(
                    color: AppTokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(amountLabel, style: AppTypography.heading3),
              ],
            );
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                dateAndAmount,
                const SizedBox(width: 6),
                if (chips.isNotEmpty) Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var index = 0; index < chips.length; index++) ...[
                          if (index > 0) const SizedBox(width: 6),
                          chips[index],
                        ],
                      ],
                    ),
                  ),
                ),
                if (chips.isNotEmpty) const SizedBox(width: 6),
                const AppChevronDown(),
              ],
            );
          },
        ),
      ),
    );
  }

  /// 가게 행을 누르면 품목과 메모를 펼친다.
  Widget _merchant(
    BuildContext context,
    HomeTransactionData transaction,
    int index,
  ) {
    final expanded = expandedTransactions.contains(index);
    final note = transaction.memo;
    final showNote = (note?.trim().isNotEmpty ?? false) ||
        (transaction.items.isNotEmpty && noteEditable);
    final hasDetails = transaction.items.isNotEmpty || showNote;
    return Column(
      key: Key('home-merchant-group-$index'),
      children: [
        AppSwipeActions(
          itemId: transaction.id,
          actionsAlignment: Alignment.topRight,
          showHint: showSwipeHint && index == 0,
          onHintFinished: onSwipeHintFinished,
          actions: [
            _swipeAction('Edit expense', const AppIcon(AppIconData.pencilChubby, size: 20, color: AppTokens.textPrimary), AppTokens.surface, () => onEditTransaction?.call(transaction)),
            const SizedBox(width: 6),
            _swipeAction('Delete expense', const AppTrashIcon(), AppTokens.statusDanger, () => onDeleteTransaction?.call(transaction)),
          ],
          childBuilder: (context, reveal) => Column(mainAxisSize: MainAxisSize.min, children: [
          InkWell(
          key: Key('home-merchant-$index-${transaction.merchant}'),
          onTap: () => onToggleTransaction(index, hasDetails ? context : null),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Container(key: Key('home-merchant-icon-$index-${transaction.merchant}'), width: 34, height: 34, alignment: Alignment.center, decoration: const BoxDecoration(color: AppTokens.surface, shape: BoxShape.circle), child: Container(width: 10, height: 10, decoration: BoxDecoration(color: transaction.method.color, shape: BoxShape.circle))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        transaction.merchant,
                        style: AppTypography.bodyMediumStrong,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${transaction.method.name} · '
                        '${transaction.itemCount} item${transaction.itemCount == 1 ? '' : 's'}',
                        style: AppTypography.caption.copyWith(
                          color: AppTokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatHomeMoney(transaction.cents),
                  style: AppTypography.bodyMediumStrong,
                ),
                const SizedBox(width: 8),
                SizedBox(width: 28, height: 28, child: Center(child: AppIcon(
                  expanded ? AppIconData.chevronUp : AppIconData.chevronDown,
                  key: Key('home-merchant-chevron-$index'),
                  size: 16,
                  color: AppPalette.neutral600,
                ))),
              ],
            ),
          ),
          ),
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          onEnd: expanded ? () => onTransactionExpansionComplete?.call(context) : null,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (expanded) for (final item in transaction.items) _item(item, rightPadding: 36 - 4 * reveal),
            if (expanded && showNote) _merchantNote(transaction, index, note),
          ]),
        ),
          ]),
        ),
      ],
    );
  }

  /// 펼친 거래 아래에 메모와 편집 동작을 표시한다.
  Widget _merchantNote(HomeTransactionData transaction, int index, String? note) => Column(children: [
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 44, top: 2),
            child: note?.trim().isNotEmpty ?? false
                ? InkWell(
                    onTap: noteEditable ? () => onOpenNoteEditor(
                      transaction,
                    ) : null,
                    child: Container(
                      key: Key(
                        'home-merchant-note-$index-${transaction.merchant}',
                      ),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: AppTokens.surface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const AppIcon(AppIconData.chatBubbleOval, size: 16, color: AppTokens.textPrimary),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              note!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: InkWell(
                      onTap: () => onOpenNoteEditor(
                        transaction,
                      ),
                      child: Text(
                        '+ Add note',
                        style: AppTypography.bodyMediumStrong.copyWith(
                          color: AppPalette.purple500,
                        ),
                      ),
                    ),
                  ),
          ),
        ]);

  /// 스와이프 후 표시할 거래 동작 아이콘을 같은 크기로 제공한다.
  Widget _swipeAction(String label, Widget icon, Color background, VoidCallback onTap) => Semantics(
    label: label,
    button: true,
    child: Material(
      color: background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: Key('home-swipe-$label'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: 40, height: 40, child: Center(child: icon)),
      ),
    ),
  );

  /// 카테고리와 금액의 자리를 확보하고 남은 너비에 맞춰 품목명을 줄인다.
  Widget _item(HomeTransactionItem item, {double rightPadding = 0}) {
    final badge = item.category == null ? null : Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        item.category!,
        style: AppTypography.labelSmall.copyWith(color: AppPalette.neutral600),
      ),
    );
    final amount = Text(
      formatHomeMoney(item.cents),
      key: Key('home-item-amount-${item.id}'),
      style: AppTypography.bodyMedium.copyWith(color: AppPalette.neutral600),
    );
    return Padding(
      key: Key('home-item-${item.id}'),
      padding: EdgeInsets.only(left: 44, top: 10, right: rightPadding),
      child: Row(
        children: [
          if (item.category != null) ...[AppCategoryIcon(category: item.category!), const SizedBox(width: AppSpacing.sm)],
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                const nameGap = 6.0;
                // 아주 좁은 행에서도 말줄임표 한 글자와 가격 간격을 확보한다.
                final ellipsisWidth = MediaQuery.textScalerOf(context).scale(AppTypography.bodyMedium.fontSize!);
                final badgeWidth = (constraints.maxWidth - nameGap - ellipsisWidth).clamp(0.0, double.infinity);
                return Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyMedium.copyWith(
                          color: item.category == 'Tax & Tip'
                              ? AppTokens.textSecondary
                              : AppTokens.textPrimary,
                        ),
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: nameGap),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: badgeWidth),
                        child: FittedBox(fit: BoxFit.scaleDown, child: badge),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          amount,
        ],
      ),
    );
  }
}
