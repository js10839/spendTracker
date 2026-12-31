// KO: 예정 수입의 유형·입금일·금액과 빈 상태·재시도를 표시하고 수입 추가 또는 급여 편집을 연결한다. | EN: Shows upcoming income types, dates, amounts, empty and retry states, and opens income addition or paycheck editing via callbacks.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../models/income_models.dart';
import 'wallet_list_rows.dart';

/// 예정 수입과 조회 상태, 수입 추가 진입점을 표시한다.
class WalletIncomeSection extends StatelessWidget {
  const WalletIncomeSection({
    super.key,
    required this.isMember,
    required this.plans,
    required this.hasError,
    required this.onRetry,
    required this.onAdd,
    required this.onEdit,
  });

  final bool isMember;
  final List<IncomePlan>? plans;
  final bool hasError;
  final VoidCallback onRetry;
  final VoidCallback onAdd;
  final ValueChanged<IncomePlan> onEdit;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Income', style: AppTypography.bodyMediumStrong),
      const SizedBox(height: AppSpacing.md),
      if (hasError) ...[
        Text(
          'Unable to load upcoming income.',
          style: AppTypography.bodyMedium.copyWith(
            color: AppTokens.textSecondary,
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Try again')),
      ] else if (!isMember || plans?.isEmpty == true) ...[
        Text(
          'No upcoming income',
          style: AppTypography.bodyMedium.copyWith(
            color: AppTokens.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (plans?.isNotEmpty ?? false) ...[
        Material(
          color: AppTokens.background,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: 6,
            ),
            child: Column(
              children: [for (final plan in plans!) _incomeRow(context, plan)],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      WalletAddRow(
        label: 'Add income',
        color: AppTokens.textPrimary,
        onTap: onAdd,
      ),
    ],
  );

  /// 다음 예정 입금일과 금액을 표시한다.
  Widget _incomeRow(BuildContext context, IncomePlan plan) {
    final date = plan.displayDate;
    final frequency = switch (plan.frequency) {
      'weekly' => 'Weekly',
      'biweekly' => 'Biweekly',
      'monthly' => 'Monthly',
      _ => null,
    };
    final title = switch (plan.type) {
      'paycheck' => 'Paycheck',
      'cashback' => 'Cashback',
      _ => 'Other',
    };
    final wholeDollars = MaterialLocalizations.of(context)
        .formatDecimal(plan.amountCents ~/ 100);
    final cents = plan.amountCents % 100;
    final formatted =
        '+\$$wholeDollars${cents == 0 ? '' : '.${cents.toString().padLeft(2, '0')}'}';
    final weekday = MaterialLocalizations.of(context)
        .formatMediumDate(date)
        .split(',')
        .first;
    final subtitle = [
      ?frequency,
      '$weekday ${date.month}/${date.day}',
    ].join(' · ');
    return InkWell(
      onTap: plan.type == 'paycheck'
          ? () => onEdit(plan)
          : () => showComingSoonToast(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Row(
          spacing: AppSpacing.lg,
          children: [
            WalletRowSwatch(
              background: AppTokens.brandLime,
              glyph: '\$',
              foreground: AppTokens.textPrimary,
              glyphStyle: AppTypography.bodyMediumStrong,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(title, style: AppTypography.bodyLargeStrong),
                  Text(
                    subtitle,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppTokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  Flexible(
                    child: Text(
                      formatted,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyLargeStrong,
                    ),
                  ),
                  const SizedBox(
                    width: 11,
                    height: 25,
                    child: Center(
                      child: Icon(
                        Icons.chevron_right,
                        size: 16,
                        color: AppTokens.borderStrong,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
