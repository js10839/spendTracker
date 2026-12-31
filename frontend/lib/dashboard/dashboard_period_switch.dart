// KO: 캐러셀 아래 보라색 기간 선택 바를 그린다. 달력 월 또는 카드 명세서 사이클을 표시하고 이전·다음 기간으로 이동한다. | EN: Renders the purple period control beneath the carousel, showing the calendar month or statement cycle and paging to adjacent periods.

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../design_system/tokens.dart';
import '../design_system/typography.dart';

/// 월과 명세서 사이클에 같은 기간 선택 버튼을 사용한다.
class DashboardPeriodSwitch extends StatelessWidget {
  const DashboardPeriodSwitch({
    super.key,
    required this.label,
    required this.isCycle,
    required this.onPrevious,
    required this.onNext,
    this.onPickMonth,
  });

  final String label;
  final bool isCycle;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onPickMonth;

  static const _size = 40.0;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.textScalerOf(context)
        .scale(24)
        .clamp(_size, 72.0);
    final title = Text(
      label,
      textAlign: TextAlign.center,
      style: AppTypography.bodyLarge.copyWith(color: AppTokens.textInverse),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return SizedBox(
      key: const Key('dashboard-month-pill'),
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTokens.brandPurple,
          borderRadius: BorderRadius.circular(AppRadius.full),
          boxShadow: [
            BoxShadow(
              color: AppComponentColors.shadowPurple.withValues(alpha: .18),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Row(
              children: [
                _arrow(
                  isCycle ? 'Previous cycle' : 'Previous month',
                  'month_previous.svg',
                  onPrevious,
                ),
                Expanded(
                  child: onPickMonth == null
                      ? Center(child: title)
                      : TextButton(onPressed: onPickMonth, child: title),
                ),
                _arrow(
                  isCycle ? 'Next cycle' : 'Next month',
                  'month_next.svg',
                  onNext,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 탐색할 수 없는 방향도 같은 공간을 유지한다.
  Widget _arrow(String label, String asset, VoidCallback? action) => IconButton(
    tooltip: label,
    onPressed: action,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: _size, height: _size),
    icon: Opacity(
      opacity: action == null ? .4 : 1,
      child: SvgPicture.asset('assets/dashboard/$asset'),
    ),
  );
}
