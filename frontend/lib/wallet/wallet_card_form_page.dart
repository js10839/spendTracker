// KO: 결제수단 추가·수정 폼에서 이름·색상·마감일을 편집하고 현재 사이클 조회와 카드 저장·삭제를 처리한다. | EN: Handles name, color, and closing-day fields, current cycle lookup, and saving or deleting cards.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calendar/calendar_access.dart';
import '../models/calendar_models.dart';
import '../data/payment_methods/payment_method_repository.dart';
import '../design_system/closing_day_picker.dart';
import '../design_system/color_picker.dart';
import '../design_system/components.dart';
import '../design_system/scroll_bottom_fade.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../models/payment_method.dart';
import '../notifications/card_reminders.dart';
import 'wallet_colors.dart';
import 'widgets/wallet_credit_limit_sheet.dart';
import 'widgets/wallet_delete_button.dart';
import 'widgets/wallet_delete_dialog.dart';

/// 카드 추가와 기존 카드 수정을 같은 입력 화면에서 처리한다.
class WalletCardFormPage extends StatefulWidget {
  const WalletCardFormPage({super.key, this.method, this.cashLikeOnly = false});
  final PaymentMethod? method;
  final bool cashLikeOnly;
  @override
  State<WalletCardFormPage> createState() => _WalletCardFormPageState();
}

class _WalletCardFormPageState extends State<WalletCardFormPage> {
  late final TextEditingController _name;
  late bool _credit;
  int? _day;
  late Color _selectedColor;
  CalendarWindow? _currentCycle;
  bool _cycleFailed = false;
  bool _saving = false;
  bool _failed = false;

  /// 서버의 현재 사이클은 저장된 회원 신용카드에만 조회한다.
  bool get _hasSavedCycle => widget.method?.type == 'credit';

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.method?.name ?? '');
    _credit = !widget.cashLikeOnly && widget.method?.type != 'cash-like';
    _day = widget.method?.closingDay;
    _selectedColor = widget.method == null
        ? AppPalette.accentRed
        : walletCardColor(widget.method!.color);
    if (_hasSavedCycle) unawaited(_loadCurrentCycle());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// 편집 중인 날짜와 별도로 서버에 저장된 카드의 현재 사이클을 조회한다.
  Future<void> _loadCurrentCycle() async {
    setState(() => _cycleFailed = false);
    try {
      final access = CalendarAccess.instance;
      if (access == null) throw StateError('Calendar access is unavailable');
      final cycle = await access.loadCurrentCardCycle(widget.method!.id);
      if (mounted) setState(() => _currentCycle = cycle);
    } catch (_) {
      if (mounted) setState(() => _cycleFailed = true);
    }
  }

  /// 서버의 시작일과 마지막 날을 앱의 날짜 형식으로 표시한다.
  String _formatCurrentCycle(BuildContext context, CalendarWindow cycle) {
    final formatDate = MaterialLocalizations.of(context).formatShortMonthDay;
    return '${formatDate(cycle.start)} – ${formatDate(cycle.endInclusive)}';
  }

  /// 추가하거나 수정한 결제수단을 서버에 저장한다.
  Future<void> _save() async {
    if (_saving || _name.text.trim().isEmpty || (_credit && _day == null)) {
      return;
    }
    setState(() {
      _saving = true;
      _failed = false;
    });
    final name = _name.text.trim();
    final color =
        '#${_selectedColor.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
    try {
      if (widget.method != null) {
        await PaymentMethodRepository.instance.updatePaymentMethod(
          paymentMethodId: widget.method!.id,
          name: name,
          closingDay: _credit ? _day : null,
          color: color,
        );
      } else {
        if (_credit) {
          await PaymentMethodRepository.instance.createCreditCard(
            name: name,
            closingDay: _day!,
            color: color,
          );
        } else {
          await PaymentMethodRepository.instance.createCashLike(
            name: name,
            color: color,
          );
        }
      }
      _finishChange();
    } on CreditCardLimitReached {
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      final seePro = await showWalletCreditLimitSheet(context);
      if (!mounted) return;
      setState(() => _saving = false);
      if (seePro == true) showComingSoonToast(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _saving = false;
        });
      }
    }
  }

  /// 저장된 카드만 삭제하고 성공한 경우 지갑 목록으로 돌아간다.
  Future<void> _confirmDelete(PaymentMethod method) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final deleted = await showWalletDeleteDialog(
      context,
      title: 'Delete this card?',
      summary: method.name,
      cardColor: walletCardColor(method.color),
      description: 'It’ll be removed from your wallet and calendar. Past expenses stay in your history.',
      failureMessage: 'Unable to delete this card. Please try again.',
      onDelete: () => PaymentMethodRepository.instance.archivePaymentMethod(method.id),
    );
    if (deleted == true) _finishChange();
  }

  /// 성공한 카드 변경은 마감 알림과 지갑 목록에 전달한다.
  void _finishChange() {
    unawaited(CardReminders.instance.sync().catchError((Object _) {}));
    if (mounted) Navigator.of(context).pop(true);
  }

  /// 카드 종류별 배치에 같은 저장 버튼을 사용한다.
  AppButton get _saveButton => AppButton(
    label: widget.method == null ? 'Add' : 'Save',
    variant: AppButtonVariant.wallet,
    disabledBackgroundColor: widget.method == null ? AppTokens.borderSubtle : null,
    disabledForegroundColor: widget.method == null ? AppTokens.textDisabled : null,
    onPressed: _saving || _name.text.trim().isEmpty || (_credit && _day == null)
        ? null
        : _save,
  );

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      backgroundColor: AppTokens.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              SizedBox(
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.chevron_left),
                      ),
                    ),
                    Text(
                      widget.method == null ? 'Add to wallet' : 'Edit a card',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyLargeStrong,
                    ),
                    if (widget.method case final method? when !method.isBuiltInCash)
                      Align(
                        alignment: Alignment.centerRight,
                        child: WalletDeleteButton(
                          label: 'Delete card',
                          onPressed: _saving ? null : () => _confirmDelete(method),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: AppScrollWithBottomFade(
                  child: ListView(children: [
                    const SizedBox(height: 14),
                    if (!widget.cashLikeOnly) ...[
                      AppSegmentedControl(
                        tone: AppSegmentedControlTone.wallet,
                        selectedIndex: _credit ? 0 : 1,
                        labels: const ['Credit card', 'Debit · Cash-like'],
                        onChanged: (index) {
                          if (widget.method != null) {
                            showAppToast(context, message: "Can't edit card type");
                            return;
                          }
                          setState(() => _credit = index == 0);
                        },
                      ),
                      const SizedBox(height: 14),
                    ],
                    Text(
                      'Card name',
                      style: AppTypography.bodyMediumStrong.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppInput(
                      controller: _name,
                      hintText: '',
                      inputStyle: AppInputStyle.wallet,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _credit
                          ? 'No card number needed — just a name and a closing date.'
                          : 'No card number needed — just a name.',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_credit) ...[
                      Text(
                        'Statement closing date',
                        style: AppTypography.bodyMediumStrong.copyWith(
                          color: AppTokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '!  Not your payment due date — see your statement',
                          style: AppTypography.bodyMediumStrong,
                        ),
                      ),
                      const SizedBox(height: 8),
                      AppDaySelectionGrid(
                        itemCount: 31,
                        emptyHeight: 48,
                        itemBuilder: (context, index) {
                          final day = index + 1;
                          return GestureDetector(
                            onTap: () => setState(() => _day = day),
                            child: Container(
                              height: 48,
                              alignment: Alignment.topLeft,
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: day == DateTime.now().day
                                    ? AppTokens.brandPurple
                                    : AppTokens.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: day == _day
                                    ? Border.all(
                                        color: _selectedColor,
                                        width: 1.5,
                                      )
                                    : null,
                              ),
                              child: Text(
                                '$day',
                                style: AppTypography.bodyMedium.copyWith(
                                  color: day == DateTime.now().day
                                      ? AppTokens.textInverse
                                      : AppTokens.textPrimary,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: [
                            Text(
                              'Current cycle',
                              style: AppTypography.bodyMedium.copyWith(
                                color: AppTokens.textSecondary,
                              ),
                            ),
                            // TODO: 카드 저장 전 미리보기는 API가 지원할 때 연결한다.
                            if (_currentCycle case final cycle?)
                              Text(
                                _formatCurrentCycle(context, cycle),
                                style: AppTypography.bodyMediumStrong,
                              )
                            else if (_cycleFailed)
                              TextButton(
                                onPressed: _loadCurrentCycle,
                                child: const Text('Try again'),
                              )
                            else if (_hasSavedCycle)
                              Text(
                                'Loading…',
                                style: AppTypography.bodyMedium.copyWith(
                                  color: AppTokens.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTokens.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'No statement cycle — this card shows up by calendar month on your home and dashboard.',
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppTokens.textBody,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      'Color',
                      style: AppTypography.bodyMediumStrong.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppColorPicker(
                      selected: _selectedColor,
                      onSelected: (color) =>
                          setState(() => _selectedColor = color),
                    ),
                    if (_failed)
                      Text(
                        'Unable to save. Please try again.',
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppTokens.statusDanger,
                        ),
                      ),
                    const SizedBox(height: AppSpacing.lg),
                    if (_credit) ...[
                      _saveButton,
                      const SizedBox(height: AppSpacing.md),
                    ],
                  ]),
                ),
              ),
              if (!_credit) ...[
                _saveButton,
                const SizedBox(height: AppSpacing.md),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
