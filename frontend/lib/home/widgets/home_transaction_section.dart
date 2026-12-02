import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../home_format.dart';
import '../home_transaction_data.dart';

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
    required this.merchantNotes,
    required this.onExpand,
    required this.onCollapse,
    required this.onCollapseAll,
    required this.onToggleTransaction,
    required this.onOpenNoteEditor,
    this.onDeleteTransaction,
    this.showSwipeHint = false,
    this.onSwipeHintFinished,
    this.highlightTransactionId,
    this.highlightTransactionKey,
  });
  final DateTime selectedDate;
  final int view;
  final List<HomeTransactionData> transactions;
  final bool isToday, noteEditable;
  final bool expanded;
  final Set<int> expandedTransactions;
  final Map<(DateTime, String), String> merchantNotes;
  final VoidCallback onExpand, onCollapse, onCollapseAll;
  final ValueChanged<int> onToggleTransaction;
  final ValueChanged<HomeTransactionData> onOpenNoteEditor;
  final ValueChanged<HomeTransactionData>? onDeleteTransaction;
  final bool showSwipeHint;
  final VoidCallback? onSwipeHintFinished;
  final String? highlightTransactionId;
  final GlobalKey? highlightTransactionKey;

  /// 전달받은 거래로 날짜별 지출 요약과 상세 목록을 표시한다.
  @override
  Widget build(BuildContext context) {
    final totalCents = transactions.fold<int>(
      0,
      (sum, transaction) => sum + transaction.cents,
    );
    if (!expanded && transactions.isNotEmpty) {
      return _collapsedDaySummary(isToday, totalCents);
    }
    // 같은 결제수단의 여러 거래는 하나의 비율 구간으로 합친다.
    final methodTotals = <String, (HomeTransactionMethod, int)>{};
    for (final transaction in transactions) {
      final previous = methodTotals[transaction.method.id];
      methodTotals[transaction.method.id] = (transaction.method, (previous?.$2 ?? 0) + transaction.cents);
    }
    final barMethods = methodTotals.values.where((entry) => entry.$2 > 0).toList();
    final methodCount = transactions
        .map((transaction) => transaction.method.id)
        .toSet()
        .length;
    final itemCount = transactions.fold<int>(
      0,
      (sum, transaction) => sum + transaction.itemCount,
    );
    final weekday = const [
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ][selectedDate.weekday - 1];
    return Container(
      key: const Key('home-day-summary'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        18,
        AppSpacing.xl,
        AppSpacing.md,
      ),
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
                          '$weekday, ${homeMonths[selectedDate.month - 1]} ${selectedDate.day}',
                          style: AppTypography.bodyMediumStrong,
                        ),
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
                const SizedBox(width: 28),
                Text(
                  transactions.isEmpty ? '\$0' : formatHomeMoney(totalCents),
                  style: AppTypography.heading2,
                ),
                const SizedBox(width: 6),
                RotatedBox(quarterTurns: transactions.isEmpty && !expanded ? 2 : 0, child: const AppChevronDown(key: Key('home-day-detail-chevron'))),
              ],
            ),
          ),
          if (barMethods.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                key: const Key('home-day-method-bar'),
                height: 8,
                child: Row(
                  children: [
                    for (
                      var index = 0;
                      index < barMethods.length;
                      index++
                    ) ...[
                      if (index > 0) const SizedBox(width: 2),
                      Expanded(
                        flex: barMethods[index].$2,
                        child: ColoredBox(
                          color: barMethods[index].$1.color,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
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
          if (expandedTransactions.any((index) => index >= 0 && index < transactions.length && transactions[index].items.isNotEmpty)) ...[
            const SizedBox(height: 10),
            InkWell(
              key: const Key('home-day-collapse-all'),
              onTap: onCollapseAll,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: AppTokens.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('Collapse All', style: AppTypography.labelMedium.copyWith(color: AppPalette.neutral600)),
                    const SizedBox(width: 6),
                    SvgPicture.asset('assets/home/imgDayChevronUp.svg'),
                  ]),
              ),
            ),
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
    final date = DateUtils.dateOnly(selectedDate);
    final note = merchantNotes[(date, transaction.id)] ?? transaction.memo;
    return Column(
      key: Key('home-merchant-group-$index'),
      children: [
        AppSwipeActions(
          itemId: transaction.id,
          showHint: showSwipeHint && index == 0,
          onHintFinished: onSwipeHintFinished,
          actions: [
            _swipeAction('Edit expense', 'assets/home/swipe_edit.svg', AppTokens.surface, () {
              // TODO: 팀원이 만든 공통 거래 입력 화면을 수정 모드로 연결한다.
            }),
            const SizedBox(width: 6),
            _swipeAction('Delete expense', 'assets/home/swipe_delete.svg', AppTokens.statusDanger, () => onDeleteTransaction?.call(transaction)),
          ],
          child: Column(mainAxisSize: MainAxisSize.min, children: [
          InkWell(
          key: Key('home-merchant-$index-${transaction.merchant}'),
          onTap: () => onToggleTransaction(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                if (transaction.method.previewAsset != null)
                  SvgPicture.asset('assets/home/${transaction.method.previewAsset}', key: Key('home-merchant-icon-$index-${transaction.merchant}'))
                else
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
                const SizedBox(width: 6),
                SvgPicture.asset(
                  'assets/home/${expanded ? 'imgDayChevronUp.svg' : 'imgDayChevron.svg'}',
                  key: Key('home-merchant-chevron-$index'),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
            ),
          ),
          ),
          ]),
        ),
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (expanded) for (final item in transaction.items) _item(item),
            if (expanded && ((note?.trim().isNotEmpty ?? false) || (transaction.items.isNotEmpty && noteEditable))) _merchantNote(transaction, index, note),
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
                          SvgPicture.asset('assets/home/imgDayNote.svg'),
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
  Widget _swipeAction(String label, String asset, Color color, VoidCallback onTap) => Semantics(
    label: label,
    button: true,
    child: Material(
      color: color,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: Key('home-swipe-$label'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: 40, height: 40, child: Center(child: SvgPicture.asset(asset))),
      ),
    ),
  );

  /// 품목명과 카테고리는 왼쪽에서 줄바꿈하고 금액은 오른쪽 20px 패딩에 맞춘다.
  Widget _item(HomeTransactionItem item) {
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
      key: Key('home-item-amount-${item.name}'),
      style: AppTypography.bodyMedium.copyWith(color: AppPalette.neutral600),
    );
    return Padding(
      key: Key('home-item-${item.name}'),
      padding: const EdgeInsets.only(left: 44, top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.category != null) ...[AppCategoryIcon(category: item.category!), const SizedBox(width: AppSpacing.sm)],
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  item.name,
                  softWrap: true,
                  style: AppTypography.bodyMedium.copyWith(
                    color: item.category == 'Tax & Tip'
                        ? AppTokens.textSecondary
                        : AppTokens.textPrimary,
                  ),
                ),
                ?badge,
              ],
            ),
          ),
          const SizedBox(width: 6),
          amount,
        ],
      ),
    );
  }
}
