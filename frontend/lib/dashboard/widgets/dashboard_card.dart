// KO: 대시보드 하단 분석 카드의 공통 여백·테두리와 Spending·Breakdown의 상세 버튼을 정의한다. | EN: Defines the analytics card padding and border and the details button shared by Spending and Breakdown.

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../design_system/components.dart' show showComingSoonToast;
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

class DashboardCard extends StatelessWidget {
  const DashboardCard({super.key, required this.child, this.horizontalPadding = AppSpacing.xl, this.color = AppTokens.background});

  final Widget child;
  final double horizontalPadding;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: AppTokens.borderSubtle),
      borderRadius: BorderRadius.circular(AppRadius.lg),
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: AppSpacing.lg,
      ),
      child: child,
    ),
  );
}

class DashboardDetailsButton extends StatelessWidget {
  const DashboardDetailsButton({super.key, required this.title, this.labelStyle});

  final String title;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    if (labelStyle != null) {
      return InkWell(
        onTap: () => showComingSoonToast(context),
        child: Text(title, style: labelStyle),
      );
    }
    return Tooltip(
      message: '$title details',
      child: InkWell(
        onTap: () => showComingSoonToast(context),
        child: SizedBox(
          width: 24,
          height: 24,
          child: Align(
            alignment: Alignment.centerRight,
            child: SvgPicture.asset(
              'assets/dashboard/statement_chevron.svg',
              width: 16,
              height: 16,
            ),
          ),
        ),
      ),
    );
  }
}

TextStyle get dashboardCaption =>
    AppTypography.caption.copyWith(color: AppTokens.textSecondary);
