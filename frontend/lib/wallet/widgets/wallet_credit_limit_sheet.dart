// KO: 신용카드 한도 안내와 Pro 선택을 바텀시트로 표시한다. | EN: Shows the credit-card limit and Pro action in a bottom sheet.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../models/payment_method.dart';

/// 신용카드 한도를 안내하고, 지갑에서 열었을 때는 Debit 추가 경로를 제공한다.
Future<bool?> showWalletCreditLimitSheet(
  BuildContext context, {
  VoidCallback? onAddDebit,
}) => showModalBottomSheet<bool>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppTokens.background,
  barrierColor: AppTokens.overlayDim,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
  ),
  builder: (sheetContext) => SafeArea(
    top: false,
    minimum: const EdgeInsets.only(bottom: AppSpacing.fiveXL),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        0,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: AppSpacing.fourXL,
            height: AppSpacing.xs,
            decoration: BoxDecoration(
              color: AppTokens.borderSubtle,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.twoXL),
            child: Column(
              spacing: AppSpacing.sm,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTokens.statusDanger,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: Text(
                      '$freeCreditCardLimit / $freeCreditCardLimit credit cards on Free',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMediumStrong.copyWith(
                        color: AppTokens.textInverse,
                      ),
                    ),
                  ),
                ),
                Text(
                  'Track more cards with Pro',
                  textAlign: TextAlign.center,
                  style: AppTypography.heading2,
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(
                    'Free covers $freeCreditCardLimit credit cards. '
                    'Debit cards and cash are always unlimited. '
                    'Pro gives you unlimited credit cards and 50 receipt scans a month.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppPalette.neutral600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          AppButton(
            label: 'See Pro',
            variant: AppButtonVariant.wallet,
            onPressed: () => Navigator.pop(sheetContext, true),
          ),
          if (onAddDebit != null) ...[
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: 'Add a debit card',
              variant: AppButtonVariant.dialogSurface,
              onPressed: onAddDebit,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: 'Not now',
            variant: AppButtonVariant.dialogSurface,
            foregroundColor: AppPalette.neutral600,
            onPressed: () => Navigator.pop(sheetContext),
          ),
        ],
      ),
    ),
  ),
);
