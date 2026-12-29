// 대시보드 상단 보라색 영역의 이번 달 총지출, 카드 캐러셀, 페이지 표시 점과 로딩 상태를 조립한다.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../home/home_format.dart';
import '../../models/payment_method.dart';
import '../dashboard_color.dart';
import '../../models/dashboard_models.dart';
import 'dashboard_carousel_card.dart';
import 'dashboard_month_card.dart';
import 'dashboard_statement_card.dart';

/// 지갑 결제수단을 캐러셀에 표시하고 선택한 결제수단을 페이지에 전달한다.
class DashboardHeader extends StatelessWidget {
  const DashboardHeader({
    super.key,
    required this.summary,
    required this.methods,
    required this.today,
    required this.controller,
    required this.selectedMethodId,
    required this.onSelected,
  });

  final DashboardSummary? summary;
  final List<PaymentMethod> methods;
  final DateTime today;
  final PageController controller;
  final String? selectedMethodId;
  final ValueChanged<PaymentMethod?> onSelected;

  /// 로딩 상태에서도 캐러셀의 카드 비율과 헤더 숫자 높이를 공유한다.
  @override
  Widget build(BuildContext context) {
    final summary = this.summary;
    final statements = {
      for (final statement
          in summary?.statements ?? const <DashboardStatement>[])
        statement.paymentMethodId: statement,
    };
    final loading = summary == null;
    final itemCount = loading ? 2 : methods.length + 1;
    final selectedIndex =
        methods.indexWhere((entry) => entry.id == selectedMethodId) + 1;
    final cardHeight = dashboardCarouselCardHeight(
      MediaQuery.textScalerOf(context),
    );
    final amountStyle = AppTypography.displayAmount.copyWith(
      color: AppTokens.textInverse,
      fontSize: 20,
      letterSpacing: -.4,
    );
    final placeholderColor = AppTokens.textInverse.withValues(alpha: .24);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs, bottom: AppSpacing.xl),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Spent this month',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppTokens.textInverse.withValues(alpha: .7),
                    ),
                  ),
                ),
                if (loading)
                  DecoratedBox(
                    key: const Key('dashboard-total-skeleton'),
                    decoration: ShapeDecoration(
                      color: placeholderColor,
                      shape: const StadiumBorder(),
                    ),
                    child: SizedBox(
                      width: 80,
                      child: ExcludeSemantics(
                        child: Text(' ', style: amountStyle),
                      ),
                    ),
                  )
                else
                  Text(
                    formatHomeMoney(summary.monthlySpendingCents),
                    style: amountStyle,
                  ),
              ],
            ),
          ),
          if (itemCount > 0) ...[
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              height: cardHeight,
              child: PageView.builder(
                key: loading
                    ? const Key('dashboard-statement-skeleton')
                    : const Key('dashboard-statement-carousel'),
                controller: controller,
                // 카드 사이의 기본 페이지 전환은 유지하고 양 끝의 반동과 늘어남만 막는다.
                physics: loading
                    ? const NeverScrollableScrollPhysics()
                    : const ClampingScrollPhysics(),
                scrollBehavior: ScrollConfiguration.of(context)
                    .copyWith(overscroll: false, scrollbars: false),
                itemCount: itemCount,
                onPageChanged: loading
                    ? null
                    : (index) =>
                          onSelected(index == 0 ? null : methods[index - 1]),
                itemBuilder: (context, index) => Padding(
                  // 페이지 안에서 카드 간격을 양쪽에 나눠 첫 장과 마지막 장도 중앙에 둔다.
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md / 2,
                  ),
                  child: loading
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            color: placeholderColor,
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                          ),
                        )
                      : index == 0
                      ? DashboardMonthCard(
                          key: const ValueKey('dashboard-all-cards'),
                          name: 'All cards',
                          color: AppTokens.brandPurple,
                          totalCents: summary.monthlySpendingCents,
                          comparison: summary.monthComparison,
                          onTap: () => showComingSoonToast(context),
                        )
                      : _paymentCard(
                          context,
                          methods[index - 1],
                          statements,
                          summary,
                        ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            AppPageIndicator(
              count: itemCount,
              activeIndex: selectedIndex,
              color: AppTokens.textPrimary,
              inactiveColor: AppTokens.borderSubtle,
            ),
          ],
        ],
      ),
    );
  }

  /// 신용카드 명세서와 현금성 결제수단의 월간 합계를 같은 캐러셀에 표시한다.
  Widget _paymentCard(
    BuildContext context,
    PaymentMethod method,
    Map<String, DashboardStatement> statements,
    DashboardSummary summary,
  ) {
    final statement = statements[method.id];
    void showDetails() => showComingSoonToast(context);
    if (statement != null) {
      return DashboardStatementCard(
        key: ValueKey(method.id),
        statement: statement,
        onTap: showDetails,
      );
    }

    final color = parseDashboardColor(method.color);
    final totalCents = summary.paymentMethodTotals[method.id] ?? 0;
    if (method.type == 'cash-like') {
      return DashboardMonthlyPaymentCard(
        key: ValueKey(method.id),
        name: method.name,
        color: color,
        totalCents: totalCents,
        today: today,
        onTap: showDetails,
      );
    }
    return DashboardMonthCard(
      key: ValueKey(method.id),
      name: method.name,
      color: color,
      totalCents: totalCents,
      periodLabel: '${homeMonths[today.month - 1]} ${today.year}',
      onTap: showDetails,
    );
  }
}
