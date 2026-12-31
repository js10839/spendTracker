// KO: 상단 캐러셀의 신용카드·Cash·Debit 카드 하단에 날짜 눈금과 Today 진행 표시를 그린다. | EN: Draws date ticks and the Today progress marker on credit, Cash, and Debit carousel cards.

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 캐러셀 타임라인과 기간 선택기에 월/일 형식을 사용한다.
String formatDashboardShortDate(DateTime date) => '${date.month}/${date.day}';

/// 명세서 기간과 달력 월에 같은 진행 표시를 사용한다.
class DashboardCardTimeline extends StatelessWidget {
  const DashboardCardTimeline({
    super.key,
    required this.start,
    required this.end,
    required this.spentThrough,
    required this.color,
  });

  final DateTime start;
  final DateTime end;
  final DateTime spentThrough;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final duration = end.difference(start).inDays;
    final progress = duration > 0
        ? (spentThrough.difference(start).inDays / duration)
              .clamp(0.0, 1.0)
              .toDouble()
        : 1.0;
    final days = [
      0,
      for (var offset = 7; offset <= duration - 4; offset += 7) offset,
      if (duration > 0) duration,
    ];
    final labelStyle = AppTypography.caption.copyWith(
      color: AppTokens.textSecondary,
    );
    final lineTop = MediaQuery.textScalerOf(context).scale(16) + 3;
    final labelsTop = lineTop + 12;

    return ExcludeSemantics(
      child: SizedBox(
        height: labelsTop + MediaQuery.textScalerOf(context).scale(17),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: lineTop,
                  left: 0,
                  right: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppTokens.surface,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: const SizedBox(height: 4),
                  ),
                ),
                Positioned(
                  top: lineTop,
                  left: 0,
                  width: width * progress,
                  height: 4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                for (final day in days) ...[
                  if (day > 0 && day < duration)
                    Positioned(
                      top: lineTop - 3,
                      left: width * day / duration,
                      child: const SizedBox(
                        width: 1,
                        height: 10,
                        child: ColoredBox(color: AppTokens.borderStrong),
                      ),
                    ),
                  Positioned(
                    top: labelsTop,
                    left: 0,
                    right: 0,
                    child: Align(
                      alignment: Alignment(
                        duration == 0 ? -1 : 2 * day / duration - 1,
                        0,
                      ),
                      child: Text(
                        formatDashboardShortDate(
                          start.add(Duration(days: day)),
                        ),
                        style: labelStyle,
                      ),
                    ),
                  ),
                ],
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Align(
                    alignment: Alignment(2 * progress - 1, 0),
                    child: Text('Today', style: AppTypography.labelSmall),
                  ),
                ),
                Positioned(
                  top: lineTop - 5,
                  left: (width - 14) * progress,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
