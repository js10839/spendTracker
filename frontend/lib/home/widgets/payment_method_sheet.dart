import 'package:flutter/material.dart';

import '../../calendar/calendar_models.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 결제수단을 임시 선택한 뒤 Done으로 확정한다. 닫기/드래그는 취소다.
class PaymentMethodSheet extends StatefulWidget {
  const PaymentMethodSheet({
    super.key,
    required this.methods,
    required this.maxHeight,
    this.selectedId,
    this.showAddNew = false,
  });

  final List<CalendarPaymentMethod> methods;
  final String? selectedId;
  final double maxHeight;
  final bool showAddNew;

  static Future<CalendarPaymentMethod?> show(
    BuildContext context, {
    required List<CalendarPaymentMethod> methods,
    required double maxHeight,
    String? selectedId,
    bool showAddNew = false,
  }) => showModalBottomSheet<CalendarPaymentMethod>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    // 호출 화면에서 dim과 활성 입력 필드를 함께 그린다.
    barrierColor: Colors.transparent,
    builder: (_) => PaymentMethodSheet(
      methods: methods,
      maxHeight: maxHeight,
      selectedId: selectedId,
      showAddNew: showAddNew,
    ),
  );

  @override
  State<PaymentMethodSheet> createState() => _PaymentMethodSheetState();
}

class _PaymentMethodSheetState extends State<PaymentMethodSheet> {
  late final List<CalendarPaymentMethod> _methods = [...widget.methods];
  late String? _selectedId = widget.selectedId;
  static String _ordinal(int day) {
    if (day % 100 >= 11 && day % 100 <= 13) return '${day}th';
    return '$day${switch (day % 10) {
      1 => 'st',
      2 => 'nd',
      3 => 'rd',
      _ => 'th',
    }}';
  }

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('payment-method-sheet'),
    color: AppTokens.background,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            34 +
                (MediaQuery.viewPaddingOf(context).bottom - 34).clamp(
                  0,
                  double.infinity,
                ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTokens.borderSubtle,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text('Paid with', style: AppTypography.heading3),
              const SizedBox(height: 2),
              Text(
                'Which card did you use?',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppPalette.neutral600,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final method in _methods) _chip(method),
                  if (widget.showAddNew)
                    Material(
                      color: AppTokens.background,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        key: const Key('payment-method-add-new'),
                        // TODO: 새 결제수단 생성 화면 구현 후 연결한다.
                        onTap: null,
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 9.6,
                          ),
                          child: Text(
                            '+ Add new',
                            style: AppTypography.labelMedium.copyWith(
                              color: AppTokens.brandPurple,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (_methods.isEmpty)
                Text(
                  'No cards available. Complete card setup to save spending.',
                  style: AppTypography.bodyMedium,
                ),
              const SizedBox(height: 16),
              Text(
                'Cash and debit have no statement cycle — they count in monthly totals only.',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppTokens.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 56,
                child: FilledButton(
                  key: const Key('payment-method-done'),
                  onPressed: _selectedId == null
                      ? null
                      : () => Navigator.of(context).pop(
                          _methods.firstWhere(
                            (method) => method.id == _selectedId,
                          ),
                        ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTokens.brandPurple,
                    foregroundColor: AppTokens.textInverse,
                    disabledBackgroundColor: AppTokens.borderSubtle,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    textStyle: AppTypography.heading3,
                  ),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _chip(CalendarPaymentMethod method) {
    final selected = method.id == _selectedId;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? AppTokens.textPrimary : AppTokens.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: ValueKey('payment-method-${method.id}'),
          onTap: () => setState(() => _selectedId = method.id),
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: 36,
              maxWidth: MediaQuery.sizeOf(context).width - 40,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 7.5,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  PaymentMethodDot(color: method.color),
                  Flexible(
                    child: Text(
                      method.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.labelMedium.copyWith(
                        color: selected
                            ? AppTokens.textInverse
                            : AppPalette.neutral600,
                      ),
                    ),
                  ),
                  if (method.closingDay != null)
                    Text(
                      '· ${_ordinal(method.closingDay!)}',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 입력 필드와 카드 칩에서 동일한 결제수단 색상을 표시한다.
class PaymentMethodDot extends StatelessWidget {
  const PaymentMethodDot({super.key, required this.color});
  final String color;

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)
          ? Color(int.parse('FF${color.substring(1)}', radix: 16))
          : AppTokens.textSecondary,
    ),
  );
}
