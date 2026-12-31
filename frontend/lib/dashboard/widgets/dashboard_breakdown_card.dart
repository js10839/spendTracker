// KO: 대시보드 하단의 By card와 Category breakdown에 공통으로 쓰는 도넛 차트와 범례를 그린다. | EN: Draws the shared donut chart and legend used by the Dashboard's By card and Category breakdown sections.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../home/home_format.dart';
import '../../models/dashboard_models.dart';
import 'dashboard_card.dart';

class DashboardBreakdownCard extends StatelessWidget {
  const DashboardBreakdownCard({super.key, required this.title, required this.rows});

  final String title;
  final List<DashboardAmount> rows;
  static const chartSize = 110.0;

  @override
  Widget build(BuildContext context) {
    final positive = rows.where((row) => row.cents > 0).toList();
    final total = positive.fold<int>(0, (value, row) => value + row.cents);
    final credits = rows.any((row) => row.cents < 0);
    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: DashboardDetailsButton(
                  title: title,
                  labelStyle: AppTypography.heading3,
                ),
              ),
              if (rows.isNotEmpty) DashboardDetailsButton(title: title),
            ],
          ),
          if (rows.isEmpty)
            Text('No spending for this period', style: dashboardCaption)
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (total > 0) ...[
                  CustomPaint(
                    size: const Size.square(chartSize),
                    painter: _DonutPainter(positive, total),
                  ),
                  const SizedBox(width: AppSpacing.xl),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      for (final row in rows)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: SizedBox.square(
                                dimension: 10,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: row.color,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${row.name}${row.cents > 0 ? '  ${(100 * row.cents / total).round()}%' : ''} · ${formatHomeMoney(row.cents)}',
                                style: dashboardCaption,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          if (credits && total > 0)
            Text('Shares are based on positive spending.', style: dashboardCaption),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter(this.rows, this.total);

  final List<DashboardAmount> rows;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 22.0;
    final bounds = (Offset.zero & size).deflate(stroke / 2);
    var angle = -math.pi / 2;
    for (final row in rows) {
      final sweep = 2 * math.pi * row.cents / total;
      final gap = rows.length == 1 ? 0.0 : math.min(.055, sweep / 2);
      canvas.drawArc(
        bounds,
        angle + gap / 2,
        sweep - gap,
        false,
        Paint()
          ..color = row.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter oldDelegate) =>
      oldDelegate.rows != rows || oldDelegate.total != total;
}
