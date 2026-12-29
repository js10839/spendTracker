// 상단 캐러셀 카드의 공통 틀을 정의한다. 카드 높이, 이름과 남은 일수, 금액, 하단 영역의 배치를 맡는다.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../home/home_format.dart';

/// 디자인의 카드 높이를 기준으로 글자 확대에 필요한 공간만 추가한다.
double dashboardCarouselCardHeight(TextScaler scaler) =>
    208.0 +
    math.max(
      0.0,
      _carouselTextHeight(scaler) - _carouselTextHeight(TextScaler.noScaling),
    );

/// 제목과 두 비교 행에서 실제로 사용하는 줄 높이를 합산한다.
double _carouselTextHeight(TextScaler scaler) {
  double lineHeight(TextStyle style) =>
      scaler.scale(style.fontSize!) * style.height!;
  final labelHeight = lineHeight(AppTypography.bodyMediumStrong);
  final captionHeight = lineHeight(AppTypography.caption);
  final titleHeight = math.max(
    AppSpacing.twoXL,
    math.max(
      labelHeight,
      lineHeight(AppTypography.labelSmall) + 2 * AppSpacing.xs,
    ),
  );
  return titleHeight +
      lineHeight(AppTypography.heading1) +
      captionHeight +
      2 * math.max(labelHeight, captionHeight);
}

/// 금액과 기간 표시의 정렬을 캐러셀 전체에서 맞춘다.
class DashboardCarouselCard extends StatelessWidget {
  const DashboardCarouselCard({
    super.key,
    required this.name,
    required this.color,
    required this.totalCents,
    required this.onTap,
    this.daysLeft,
    this.lastDayLabel = 'Closes today',
    this.description,
    this.descriptionColor = AppTokens.textSecondary,
    this.headerSpacing = AppSpacing.xs,
    this.footer,
  });

  final String name;
  final Color color;
  final int totalCents;
  final VoidCallback onTap;
  final int? daysLeft;
  final String lastDayLabel;
  final String? description;
  final Color descriptionColor;
  final double headerSpacing;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Material(
    color: AppTokens.background,
    shape: const RoundedRectangleBorder(
      side: BorderSide(color: AppTokens.borderSubtle),
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: headerSpacing,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: DashboardCardLabelRow(
                    gap: AppSpacing.sm,
                    leadingIcon: Icon(Icons.circle, size: 10, color: color),
                    leading: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMediumStrong,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (daysLeft case final remaining?)
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: AppSpacing.xs,
                              ),
                              child: Text(
                                switch (remaining) {
                                  <= 0 => lastDayLabel,
                                  1 => '1 day left',
                                  _ => '$remaining days left',
                                },
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.labelSmall,
                              ),
                            ),
                          ),
                        SizedBox(
                          height: AppSpacing.twoXL,
                          child: Center(
                            child: SvgPicture.asset(
                              'assets/dashboard/statement_chevron.svg',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Text(
                  formatHomeMoney(totalCents),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.heading1,
                ),
                if (description case final value?)
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(
                      color: descriptionColor,
                    ),
                  ),
              ],
            ),
            if (footer case final value?) ...[const Spacer(), value],
          ],
        ),
      ),
    ),
  );
}

/// 오른쪽은 콘텐츠 너비를 사용하고 왼쪽 이름이나 날짜는 남는 공간을 쓴다.
class DashboardCardLabelRow extends StatelessWidget {
  const DashboardCardLabelRow({
    super.key,
    required this.leading,
    required this.trailing,
    required this.gap,
    this.leadingIcon,
  });

  final Text leading;
  final Widget trailing;
  final double gap;
  final Icon? leadingIcon;

  @override
  Widget build(BuildContext context) {
    final icon = leadingIcon;
    // 글자가 커져도 앞쪽 표시와 말줄임표가 들어갈 공간은 먼저 확보한다.
    final ellipsis = TextPainter(
      text: TextSpan(text: '…', style: leading.style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final iconWidth = icon == null
        ? 0.0
        : (icon.size ?? IconTheme.of(context).size ?? AppSpacing.twoXL) + gap;
    final leadingMinimum = ellipsis.width + iconWidth;
    ellipsis.dispose();
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        spacing: gap,
        children: [
          ?icon,
          Expanded(child: leading),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.max(
                0.0,
                constraints.maxWidth - leadingMinimum - gap,
              ),
            ),
            child: trailing,
          ),
        ],
      ),
    );
  }
}
