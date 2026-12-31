// KO: Spending 카드 안의 일별 막대, 금액·날짜 축과 선택한 막대의 툴팁을 그린다. | EN: Renders daily bars, amount and date axes, and the tooltip for the selected spending bar.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../home/home_format.dart';
import '../../models/dashboard_models.dart';
import 'dashboard_spending_chart_data.dart';

class DashboardSpendingChart extends StatelessWidget {
  static const _plotHeight = 110.0;
  static const heightWithLabels = _plotHeight + 24;

  const DashboardSpendingChart({
    super.key,
    required this.buckets,
    required this.isCycle,
    required this.today,
    required this.methodOrder,
    required this.selected,
    required this.onSelected,
  });

  final List<DashboardBucket> buckets;
  final bool isCycle;
  final DateTime today;
  final List<String> methodOrder;
  final int? selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final (
      bars: bars,
      axisTop: high,
      axisSpan: span,
      axisMarks: marks,
    ) = buildDashboardSpendingChartData(
      buckets,
      methodOrder: methodOrder,
      fallbackColor: AppPalette.accentSky,
    );
    const height = _plotHeight;
    final zero = height * high / span;
    final markLabels = marks.map(_axisMoney).toList();
    final scaler = MediaQuery.textScalerOf(context);
    final axisWidth = _axisLabelWidth(
      markLabels,
      Directionality.of(context),
      scaler,
    );
    final captionHeight = scaler.scale(_caption.fontSize!) * _caption.height!;
    final current = selected;
    return LayoutBuilder(
      builder: (context, constraints) {
        final plotLeft = AppSpacing.xl + axisWidth + AppSpacing.sm;
        const plotRight = AppSpacing.xl;
        final slot =
            (constraints.maxWidth - plotLeft - plotRight) / buckets.length;
        return SizedBox(
          height: heightWithLabels,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: AppSpacing.xl,
                top: 0,
                bottom: 0,
                width: axisWidth,
                child: Stack(
                  children: [
                    for (final (index, mark) in marks.indexed)
                      Positioned(
                        top: (height * (high - mark) / span - captionHeight / 2)
                            .clamp(0.0, height),
                        child: Text(markLabels[index], style: _caption),
                      ),
                  ],
                ),
              ),
              for (final mark in marks)
                Positioned(
                  top: height * (high - mark) / span,
                  left: plotLeft,
                  right: plotRight,
                  child: ColoredBox(
                    color: mark == 0
                        ? AppTokens.borderStrong
                        : AppTokens.borderSubtle,
                    child: const SizedBox(height: 1),
                  ),
                ),
              for (final (index, bucket) in buckets.indexed)
                if (!bucket.date.isAfter(today))
                  Positioned(
                    top: 0,
                    left: plotLeft + index * slot,
                    width: slot,
                    height: height,
                    child: Semantics(
                      button: true,
                      selected: index == current,
                      label:
                          '${_dateLabel(bucket.date)}, ${formatHomeMoney(bucket.cents)}',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelected(index),
                        child: _stackedBar(
                          bars[index],
                          zero: zero,
                          scale: height / span,
                          dimmed: current != null && current != index,
                          width: math.min(18, slot * .60),
                        ),
                      ),
                    ),
                  ),
              for (final (index, bucket) in buckets.indexed)
                if (_showTick(index, buckets.length, bucket.date))
                  Positioned(
                    top: height + 7,
                    left: plotLeft + index * slot + slot / 2 - 18,
                    width: 36,
                    child: Text(
                      isCycle
                          ? '${bucket.date.month}/${bucket.date.day}'
                          : '${bucket.date.day}',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: _caption,
                    ),
                  ),
              if (current != null && current < buckets.length)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomSingleChildLayout(
                      delegate: _SpendingTooltipPosition(
                        barCenter: plotLeft + (current + .5) * slot,
                        barTop:
                            zero -
                            height *
                                positiveSpendingCents(bars[current]) /
                                span,
                      ),
                      child: DecoratedBox(
                        key: const Key('dashboard-spending-tooltip'),
                        decoration: BoxDecoration(
                          color: AppTokens.textPrimary,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _dateLabel(buckets[current].date),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: AppTypography.caption.copyWith(
                                  color: AppTokens.textInverse,
                                ),
                              ),
                              Text(
                                formatHomeMoney(buckets[current].cents),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: AppTypography.labelSmall.copyWith(
                                  color: AppTokens.textInverse,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// 툴팁에는 달을 포함해 사이클이 월 경계를 넘는 경우도 구분한다.
  String _dateLabel(DateTime date) =>
      '${homeMonths[date.month - 1]} ${date.day}';

  /// 막대의 바깥 끝만 둥글게 자르고 결제수단 경계에는 가로선을 그린다.
  Widget _stackedBar(
    List<DashboardAmount> bar, {
    required double zero,
    required double scale,
    required double width,
    required bool dimmed,
  }) {
    final baseline = positiveSpendingCents(bar) * scale;
    var above = baseline;
    var below = baseline;
    final segments = <Widget>[];
    final dividers = <double>[];
    for (final row in bar) {
      if (row.cents == 0) continue;
      final height = row.cents.abs() * scale;
      final positive = row.cents > 0;
      final edge = positive ? above : below;
      if (edge != baseline) dividers.add(edge);
      if (positive) {
        above -= height;
      } else {
        below += height;
      }
      segments.add(
        Positioned(
          top: positive ? above : edge,
          left: 0,
          right: 0,
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: dimmed ? AppTokens.borderStrong : row.color,
            ),
          ),
        ),
      );
    }
    if (segments.isEmpty) return const SizedBox.expand();

    final hasSpending = baseline > 0;
    final hasRefunds = below > baseline;
    if (hasSpending && hasRefunds) dividers.add(baseline);
    final radius = const Radius.circular(1);
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Positioned(
          top: zero - baseline,
          width: width,
          height: below,
          child: ClipRRect(
            borderRadius: BorderRadius.vertical(
              top: hasSpending ? radius : Radius.zero,
              bottom: hasRefunds ? radius : Radius.zero,
            ),
            child: Stack(
              children: [
                ...segments,
                for (final divider in dividers)
                  Positioned(
                    top: divider - .5,
                    left: 0,
                    right: 0,
                    height: 1,
                    child: const ColoredBox(color: AppTokens.borderSubtle),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  bool _showTick(int index, int count, DateTime date) {
    if (index == 0 || index == count - 1) return true;
    if (isCycle) return index % 7 == 0 && index < count - 3;
    return date.day % 5 == 0 && index < count - 2;
  }
}

/// 텍스트의 실제 크기로 툴팁을 배치하고 차트 가장자리에서 잘리지 않게 한다.
class _SpendingTooltipPosition extends SingleChildLayoutDelegate {
  const _SpendingTooltipPosition({
    required this.barCenter,
    required this.barTop,
  });

  final double barCenter;
  final double barTop;

  @override
  /// 막대 중심에서 가까운 카드 끝까지의 거리로 툴팁 너비를 제한한다.
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final halfWidth = math.min(barCenter, constraints.maxWidth - barCenter);
    return constraints.loosen().copyWith(maxWidth: 2 * halfWidth);
  }

  @override
  /// 카드 여백을 사용해 가장자리에서도 툴팁 가운데를 막대에 맞춘다.
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    barCenter - childSize.width / 2,
    math.max(0.0, barTop - childSize.height - AppSpacing.xs),
  );

  @override
  /// 선택한 막대나 차트 축이 달라지면 위치를 다시 계산한다.
  bool shouldRelayout(_SpendingTooltipPosition oldDelegate) =>
      barCenter != oldDelegate.barCenter || barTop != oldDelegate.barTop;
}

/// 기본 30px 열에 들어가지 않는 금액만큼 축을 넓힌다.
double _axisLabelWidth(
  List<String> labels,
  TextDirection direction,
  TextScaler scaler,
) {
  final painter = TextPainter(
    textDirection: direction,
    textScaler: scaler,
    maxLines: 1,
  );
  var width = 30.0;
  for (final label in labels) {
    painter.text = TextSpan(text: label, style: _caption);
    painter.layout();
    width = math.max(width, painter.width);
  }
  painter.dispose();
  return width.ceilToDouble();
}

String _axisMoney(int cents) => cents % 100 == 0
    ? '${cents < 0 ? '−' : ''}\$${cents.abs() ~/ 100}'
    : formatHomeMoney(cents);

TextStyle get _caption =>
    AppTypography.caption.copyWith(color: AppTokens.textSecondary);
