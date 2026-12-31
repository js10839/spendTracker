// KO: 지갑 결제수단의 이름·색상·마감일을 표시하고 추가와 편집을 연결하며 기본 Cash는 편집에서 제외한다. | EN: Shows wallet method names, colors, and closing days, connects add and edit callbacks, and keeps built-in Cash read-only.

import 'package:flutter/material.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../../models/payment_method.dart';
import '../wallet_colors.dart';
import 'wallet_list_rows.dart';

/// 결제수단 목록과 카드 추가 진입점을 표시한다.
class WalletPaymentMethodsSection extends StatelessWidget {
  const WalletPaymentMethodsSection({
    super.key,
    required this.methods,
    required this.onAdd,
    required this.onEdit,
  });

  final List<PaymentMethod> methods;
  final VoidCallback onAdd;
  final ValueChanged<PaymentMethod> onEdit;

  /// 날짜의 영문 서수를 표시한다.
  String _ordinal(int day) =>
      '$day${day % 100 >= 11 && day % 100 <= 13 ? 'th' : switch (day % 10) {
              1 => 'st',
              2 => 'nd',
              3 => 'rd',
              _ => 'th',
            }}';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (methods.isEmpty)
        Text(
          'No payment methods yet',
          style: AppTypography.bodyMedium.copyWith(
            color: AppTokens.textSecondary,
          ),
        )
      else
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          decoration: BoxDecoration(
            color: AppTokens.background,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              for (final method in methods)
                InkWell(
                  onTap: method.isBuiltInCash ? null : () => onEdit(method),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 30,
                          decoration: BoxDecoration(
                            color: walletCardColor(method.color),
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                method.name,
                                style: AppTypography.bodyLargeStrong,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                method.type == 'credit'
                                    ? 'Credit card · Closes on the ${_ordinal(method.closingDay!)}'
                                    : method.name.toLowerCase() == 'cash'
                                    ? 'Built in · Always available'
                                    : 'Debit card · No statement cycle',
                                style: AppTypography.bodyMedium.copyWith(
                                  color: AppTokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!(method.name.toLowerCase() == 'cash' &&
                            method.type == 'cash-like'))
                          const Icon(
                            Icons.chevron_right,
                            color: AppTokens.borderStrong,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      const SizedBox(height: 14),
      WalletAddRow(
        label: 'Add to wallet',
        color: AppTokens.brandPurple,
        onTap: onAdd,
      ),
      const SizedBox(height: 14),
      Text(
        'We never ask for card numbers.',
        style: AppTypography.bodyMedium.copyWith(
          color: AppTokens.textSecondary,
        ),
      ),
    ],
  );
}
