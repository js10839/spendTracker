// KO: 거래와 수입 폼에서 쓰는 날짜 휠 시트를 열고 날짜 범위와 확정·취소 동작을 처리한다. | EN: Presents the date-wheel sheet for expense and income forms and handles permitted dates, confirmation, and dismissal.

import 'package:flutter/material.dart';

import 'tokens.dart';
import 'typography.dart';

/// 거래와 수입 폼이 공유하는 월·일·년 날짜 휠이다.
class AppDatePickerSheet extends StatefulWidget {
  const AppDatePickerSheet({
    super.key,
    required this.initialDate,
    required this.subtitle,
    this.footer,
    this.allowFuture = false,
  });

  final DateTime initialDate;
  final String subtitle;
  final String? footer;
  final bool allowFuture;

  /// Done을 누를 때 확정한 날짜만 호출한 폼에 반환한다.
  static Future<DateTime?> show(
    BuildContext context, {
    required DateTime initial,
    required String subtitle,
    String? footer,
    bool allowFuture = false,
  }) => showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: AppTokens.overlayDim,
    builder: (_) => AppDatePickerSheet(
      initialDate: initial,
      subtitle: subtitle,
      footer: footer,
      allowFuture: allowFuture,
    ),
  );

  @override
  State<AppDatePickerSheet> createState() => _AppDatePickerSheetState();
}

class _AppDatePickerSheetState extends State<AppDatePickerSheet> {
  static const _firstYear = 1900;
  static const _lastYear = 2100;
  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final _today = DateUtils.dateOnly(DateTime.now());
  late DateTime _selected;
  late final FixedExtentScrollController _month, _day, _year;

  int get _dayCount =>
      DateUtils.getDaysInMonth(_selected.year, _selected.month);

  @override
  void initState() {
    super.initState();
    // OCR에서 미래 날짜가 오면 오늘부터 선택할 수 있게 한다.
    final initial = DateUtils.dateOnly(widget.initialDate);
    _selected = _isAllowed(initial) ? initial : _today;
    _month = FixedExtentScrollController(initialItem: _selected.month - 1);
    _day = FixedExtentScrollController(initialItem: _selected.day - 1);
    _year = FixedExtentScrollController(
      initialItem: _selected.year - _firstYear,
    );
  }

  @override
  void dispose() {
    _month.dispose();
    _day.dispose();
    _year.dispose();
    super.dispose();
  }

  void _change({int? month, int? day, int? year}) {
    final nextYear = year ?? _selected.year;
    final nextMonth = month ?? _selected.month;
    final nextDay = (day ?? _selected.day).clamp(
      1,
      DateUtils.getDaysInMonth(nextYear, nextMonth),
    );
    setState(() => _selected = DateTime(nextYear, nextMonth, nextDay));
    if (_day.hasClients && _day.selectedItem != nextDay - 1) {
      _day.jumpToItem(nextDay - 1);
    }
  }

  void _quickDate(DateTime date) {
    setState(() => _selected = date);
    _month.jumpToItem(date.month - 1);
    _day.jumpToItem(date.day - 1);
    _year.jumpToItem(date.year - _firstYear);
  }

  /// 예정 급여일만 미래 날짜까지 확정할 수 있다.
  bool _isAllowed(DateTime date) => widget.allowFuture || !date.isAfter(_today);

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('date-picker-sheet'),
    color: AppTokens.background,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
    clipBehavior: Clip.antiAlias,
    child: SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.xl,
          MediaQuery.viewPaddingOf(context).bottom
              .clamp(AppSpacing.fiveXL, double.infinity),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [
            Center(
              child: Container(
                width: AppSpacing.fourXL,
                height: AppSpacing.xs,
                decoration: BoxDecoration(
                  color: AppTokens.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xs,
                children: [
                  Text('Date', style: AppTypography.heading3),
                  Text(
                    widget.subtitle,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppPalette.neutral600,
                    ),
                  ),
                ],
              ),
            ),
            Row(
              spacing: AppSpacing.sm,
              children: [
                _quickChip('Today', _today),
                _quickChip(
                  'Yesterday',
                  DateTime(_today.year, _today.month, _today.day - 1),
                ),
              ],
            ),
            SizedBox(
              height: 220,
              child: Stack(
                children: [
                  Positioned(
                    top: 88,
                    left: 0,
                    right: 0,
                    height: 44,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppTokens.brandLime,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: Row(
                      children: [
                        _wheel(
                          label: 'Month',
                          controller: _month,
                          count: 12,
                          flex: 15,
                          alignment: Alignment.centerLeft,
                          text: (index) => _months[index],
                          onChanged: (index) => _change(month: index + 1),
                        ),
                        _wheel(
                          label: 'Day',
                          controller: _day,
                          count: _dayCount,
                          flex: 8,
                          alignment: Alignment.center,
                          text: (index) => '${index + 1}',
                          onChanged: (index) => _change(day: index + 1),
                        ),
                        _wheel(
                          label: 'Year',
                          controller: _year,
                          count: _lastYear - _firstYear + 1,
                          flex: 10,
                          alignment: Alignment.centerRight,
                          text: (index) => '${_firstYear + index}',
                          onChanged: (index) =>
                              _change(year: _firstYear + index),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (widget.footer case final footer?)
              Text(
                footer,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppTokens.textSecondary,
                ),
              ),
            SizedBox(
              height: 56,
              child: Material(
                color: _isAllowed(_selected) ? AppTokens.brandPurple : AppTokens.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: InkWell(
                  key: const Key('date-picker-done'),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: _isAllowed(_selected) ? () => Navigator.of(context).pop(_selected) : null,
                  child: Center(
                    child: Text(
                      'Done',
                      style: AppTypography.heading3.copyWith(
                        color: _isAllowed(_selected) ? AppTokens.textInverse : AppTokens.textDisabled,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  // 공통 AppChip의 선택 색·높이와 달라 시트 전용 37px 칩을 사용한다.
  Widget _quickChip(String label, DateTime date) {
    final selected = DateUtils.isSameDay(_selected, date);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppTokens.brandLime : AppTokens.surface,
        borderRadius: BorderRadius.circular(AppRadius.full),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.full),
          onTap: () => _quickDate(date),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              label,
              style:
                  (selected
                          ? AppTypography.bodyMediumStrong
                          : AppTypography.bodyMedium)
                      .copyWith(
                        color: selected
                            ? AppTokens.textPrimary
                            : AppTokens.textSecondary,
                      ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _wheel({
    required String label,
    required FixedExtentScrollController controller,
    required int count,
    required int flex,
    required Alignment alignment,
    required String Function(int) text,
    required ValueChanged<int> onChanged,
  }) => Expanded(
    flex: flex,
    child: Stack(
      children: [
        Semantics(
          label: label,
          child: ListWheelScrollView.useDelegate(
            key: Key('date-picker-${label.toLowerCase()}'),
            controller: controller,
            itemExtent: 44,
            physics: const FixedExtentScrollPhysics(),
            diameterRatio: 100,
            perspective: 0.0001,
            onSelectedItemChanged: onChanged,
            childDelegate: ListWheelChildBuilderDelegate(
              childCount: count,
              builder: (_, index) => Align(
                alignment: alignment,
                child: Text(text(index), style: AppTypography.bodyLargeStrong),
              ),
            ),
          ),
        ),
        for (final top in [true, false])
          Positioned(
            top: top ? 0 : null,
            bottom: top ? null : 0,
            left: 0,
            right: 0,
            height: 88,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: top ? Alignment.topCenter : Alignment.bottomCenter,
                    end: top ? Alignment.bottomCenter : Alignment.topCenter,
                    colors: [
                      AppTokens.background.withValues(alpha: 0.95),
                      AppTokens.background.withValues(alpha: 0.15),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
