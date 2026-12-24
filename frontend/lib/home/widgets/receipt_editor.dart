import 'dart:async';
import 'dart:math' show pi;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../calendar/calendar_models.dart';
import '../../data/categories/category_lookup.dart';
import '../../models/manual_transaction.dart';
import '../../design_system/app_icon.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../home_format.dart';
import 'category_sheet.dart';
import 'home_note_sheet.dart';
import 'payment_method_sheet.dart';
import 'receipt_date_sheet.dart';

/// 수동 입력과 영수증 수정이 공유하는 편집 폼.
///
/// 생성 시 [date]만, 수정 시 [initialValue]를 함께 전달한다. 초기값은
/// 이 위젯의 수명 동안 한 번 읽으므로 다른 영수증으로 전환할 때는 Key를 바꾼다.
/// 저장 API와 저장 후 이동은 호출 화면의 콜백으로 분리한다.
class ReceiptEditor extends StatefulWidget {
  const ReceiptEditor({
    super.key,
    required this.date,
    required this.title,
    this.initialValue,
    this.saveLabel = 'Save',
    required this.onCancel,
    required this.onSaved,
    this.methods = const [],
    this.categories = const {},
    required this.onSave,
    this.isReceiptReview = false,
    this.isExpenseEdit = false,
    this.footer,
    this.receiptTotalCents,
  });

  final DateTime date;
  final String title, saveLabel;
  final ManualTransaction? initialValue;
  final VoidCallback onCancel;
  final ValueChanged<ManualTransaction> onSaved;
  final List<CalendarPaymentMethod> methods;
  final Map<String, String> categories;
  final Future<void> Function(ManualTransaction) onSave;
  final bool isReceiptReview;
  final bool isExpenseEdit;
  final Widget? footer;

  /// 읽어낸 원본 총액이 있을 때만 계산한 합계와 비교한다.
  final int? receiptTotalCents;

  @override
  State<ReceiptEditor> createState() => _ReceiptEditorState();
}

class _ReceiptEditorState extends State<ReceiptEditor> {
  late final TextEditingController _merchant, _tax, _tip;
  late final List<_ItemDraft> _items;
  late DateTime _date;
  CalendarPaymentMethod? _method;
  String _memo = '';
  bool _saving = false;
  bool _failed = false;
  String? _receiptVerificationMessage;
  bool _showReceiptVerification = false;
  Timer? _receiptVerificationTimer;
  bool _paymentOpen = false;
  _ItemDraft? _categoryItem;
  _ItemDraft? _activeAmountItem;
  double _categoryWidth = 0;
  final _formScroll = ScrollController();
  double _paymentWidth = 0;
  final _paymentAnchor = GlobalKey();
  final _paymentLink = LayerLink();

  static final _moneyFormat = _amountFormatter(false);
  static final _signedMoneyFormat = _amountFormatter(true);

  static TextInputFormatter _amountFormatter(bool signed) =>
      TextInputFormatter.withFunction((oldValue, newValue) {
        if (newValue.text.isEmpty) return newValue;
        if (!(signed ? RegExp(r'^-?[0-9.]*$') : RegExp(r'^[0-9.]+$')).hasMatch(
          newValue.text,
        )) {
          return oldValue;
        }
        if (signed && newValue.text == '-') return newValue;
        final negative = newValue.text.startsWith('-');
        // 표시용 소수점을 제외한 숫자는 항상 센트로 해석한다.
        // 1 → 0.01, 12 → 0.12, 123 → 1.23.
        final digits = newValue.text
            .replaceAll('-', '')
            .replaceAll('.', '')
            .replaceFirst(RegExp(r'^0+'), '');
        if (digits.length > 10) return oldValue;
        final cents = int.tryParse(digits) ?? 0;
        final text = '${negative ? '-' : ''}${_decimal(cents)}';
        return TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      });

  static int _cents(String text) {
    final parts = text.replaceAll('-', '').split('.');
    final value =
        (int.tryParse(parts.first) ?? 0) * 100 +
        (parts.length == 1 ? 0 : int.tryParse(parts[1].padRight(2, '0')) ?? 0);
    return text.startsWith('-') ? -value : value;
  }

  static String _money(int cents) =>
      '${cents < 0 ? '-' : ''}\$${_decimal(cents.abs())}';
  int get _count =>
      _items.where((item) => item.name.text.trim().isNotEmpty).length;
  int get _total =>
      _items.fold(0, (sum, item) => sum + _cents(item.amount.text)) +
      _cents(_tax.text) +
      _cents(_tip.text);
  bool get _receiptMismatch => widget.receiptTotalCents != null &&
      _total != widget.receiptTotalCents;
  String get _receiptMismatchMessage {
    final difference = _total - widget.receiptTotalCents!;
    return '${_money(difference.abs())} ${difference < 0 ? 'less' : 'more'} '
        'than the receipt (${_money(widget.receiptTotalCents!)}). '
        'Check the price marked in red.';
  }
  bool get _valid =>
      _method != null &&
      _items.isNotEmpty &&
      _items.every(
        (item) =>
            item.name.text.trim().isNotEmpty &&
            item.categoryId?.isNotEmpty == true &&
            RegExp(r'^-?\d+\.\d{2}$').hasMatch(item.amount.text),
      );

  @override
  void initState() {
    super.initState();
    final initial = widget.initialValue;
    _date = DateUtils.dateOnly(initial?.date ?? widget.date);
    _merchant = TextEditingController(text: initial?.merchant ?? '');
    _tax = TextEditingController(
      text: initial == null ? '' : _decimal(initial.taxCents),
    );
    _tip = TextEditingController(
      text: initial == null ? '' : _decimal(initial.tipCents),
    );
    _memo = initial?.memo ?? '';
    _items = initial == null || initial.items.isEmpty
        ? [_ItemDraft()]
        : [for (final item in initial.items) _ItemDraft(item)];
    for (final method in widget.methods) {
      if (method.id == initial?.paymentMethodId) _method = method;
    }
    for (final item in _items) {
      if (item.amount.text.startsWith('-')) {
        _setCategory(item, ItemCategory.refund);
      }
      if (ItemCategory.fromLabel(widget.categories[item.categoryId]) ==
          ItemCategory.refund) {
        _setAmountSign(item, true);
      }
    }
    _updateReceiptVerification();
  }

  @override
  void didUpdateWidget(covariant ReceiptEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateReceiptVerification();
  }

  /// 안내 내용이 바뀔 때만 토스트를 다시 표시하고 같은 내용을 반복하지 않는다.
  void _updateReceiptVerification() {
    final message = widget.receiptTotalCents == null
        ? null
        : _receiptMismatch
        ? _receiptMismatchMessage
        : 'Matches the receipt total';
    if (message == _receiptVerificationMessage) return;
    _receiptVerificationTimer?.cancel();
    _receiptVerificationMessage = message;
    _showReceiptVerification = message != null;
    if (message != null) {
      _receiptVerificationTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _showReceiptVerification = false);
      });
    }
  }

  static String _decimal(int cents) =>
      '${cents < 0 ? '-' : ''}${cents.abs() ~/ 100}.${(cents.abs() % 100).toString().padLeft(2, '0')}';

  void _setCategory(_ItemDraft item, ItemCategory category) {
    item.category = category;
    item.categoryId = categoryIdForName(widget.categories, category.label);
  }

  void _setAmountSign(_ItemDraft item, bool negative) {
    final digits = item.amount.text.replaceAll('-', '');
    final text = '${negative ? '-' : ''}$digits';
    item.amount.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _amountChanged(_ItemDraft item) {
    if (item.amount.text.startsWith('-')) {
      _setCategory(item, ItemCategory.refund);
    } else if ((item.category ??
            ItemCategory.fromLabel(widget.categories[item.categoryId])) ==
        ItemCategory.refund) {
      item.category = null;
      item.categoryId = null;
    }
    _updateReceiptVerification();
  }

  @override
  void dispose() {
    _receiptVerificationTimer?.cancel();
    _formScroll.dispose();
    _merchant.dispose();
    _tax.dispose();
    _tip.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppTokens.overlayDim,
      builder: (_) => ReceiptDateSheet(initialDate: _date),
    );
    if (mounted && picked != null) setState(() => _date = picked);
  }

  Future<void> _pickMethod() async {
    if (_paymentOpen) return;
    FocusScope.of(context).unfocus();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final box = _paymentAnchor.currentContext!.findRenderObject()! as RenderBox;
    final scrollOffset = _formScroll.hasClients
        ? _formScroll.offset - _formScroll.position.minScrollExtent
        : 0.0;
    // 상단으로 이동한 뒤의 필드 위치를 기준으로 시트의 최대 높이를 정한다.
    final fieldBottom =
        box.localToGlobal(Offset(0, box.size.height)).dy + scrollOffset;
    final height = MediaQuery.sizeOf(context).height;
    setState(() {
      _paymentOpen = true;
      _paymentWidth = box.size.width;
    });
    if (_formScroll.hasClients && scrollOffset.abs() > 0.5) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _formScroll.jumpTo(_formScroll.position.minScrollExtent);
      } else {
        unawaited(
          _formScroll.animateTo(
            _formScroll.position.minScrollExtent,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeInOutCubic,
          ),
        );
      }
    }
    try {
      final picked = await PaymentMethodSheet.show(
        context,
        methods: widget.methods,
        selectedId: _method?.id,
        maxHeight: (height - fieldBottom - 16).clamp(120, height),
      );
      if (mounted && picked != null) setState(() => _method = picked);
    } finally {
      if (mounted) setState(() => _paymentOpen = false);
    }
  }

  // 카테고리 시트
  Future<void> _pickCategory(_ItemDraft item) async {
    if (_categoryItem != null) return;
    FocusScope.of(context).unfocus();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final box =
        item.categoryAnchor.currentContext!.findRenderObject()! as RenderBox;
    // 시트가 선택 중인 품목을 덮지 않도록 가능한 범위에서 폼을 올린다.
    final fieldBottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    final sheetTop = MediaQuery.sizeOf(context).height - 523;
    // 목표 스크롤 위치 = 현재 스크롤 위치 + 가려지는 높이 + 여백 12
    if (_formScroll.hasClients && fieldBottom > sheetTop - 12) {
      final offset = (_formScroll.offset + fieldBottom - sheetTop + 12).clamp(
        _formScroll.position.minScrollExtent,
        _formScroll.position.maxScrollExtent,
      );
      if (MediaQuery.disableAnimationsOf(context)) {
        _formScroll.jumpTo(offset);
      } else {
        unawaited(
          _formScroll.animateTo(
            offset,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
          ),
        );
      }
      if (!mounted) return;
    }
    setState(() {
      _categoryItem = item;
      _categoryWidth = box.size.width;
    });
    try {
      final picked = await CategorySheet.show(
        context,
        itemName: item.name.text,
        selected:
            item.category ??
            ItemCategory.fromLabel(widget.categories[item.categoryId]),
      );
      if (mounted && picked != null) {
        setState(() {
          _setCategory(item, picked);
          _setAmountSign(item, picked == ItemCategory.refund);
          _updateReceiptVerification();
        });
      }
    } finally {
      if (mounted) setState(() => _categoryItem = null);
    }
  }

  Future<void> _editNote() async {
    FocusScope.of(context).unfocus();
    final note = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppTokens.overlayDim,
      builder: (_) => HomeNoteSheet(date: _date, initialText: _memo),
    );
    if (mounted && note != null) setState(() => _memo = note);
  }

  Future<void> _save() async {
    if (!_valid || _saving) return;
    FocusScope.of(context).unfocus();
    final transaction = ManualTransaction(
      date: _date,
      paymentMethodId: _method!.id,
      merchant: _merchant.text.trim(),
      memo: _memo,
      taxCents: _cents(_tax.text),
      tipCents: _cents(_tip.text),
      items: [
        for (final item in _items)
          ManualTransactionItem(
            id: item.id,
            name: item.name.text.trim(),
            categoryId: item.categoryId!,
            amountCents: _cents(item.amount.text),
          ),
      ],
    );
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.onSave(transaction);
      if (mounted) {
        setState(() => _saving = false);
        widget.onSaved(transaction);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Stack(
      fit: StackFit.expand,
      children: [
        SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IgnorePointer(
                        ignoring: _saving,
                        child: Semantics(
                          button: true,
                          label: 'Back',
                          child: Material(
                            color: AppTokens.surface,
                            shape: const CircleBorder(),
                            child: InkWell(
                              key: const Key('receipt-back'),
                              customBorder: const CircleBorder(),
                              onTap: widget.onCancel,
                              child: const SizedBox.square(
                                dimension: 36,
                                child: Center(
                                  child: AppIcon(AppIconData.chevronLeft),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Text(widget.title, style: AppTypography.bodyLargeStrong),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        ignoring: _saving,
                        child: ListView(
                          key: const Key('receipt-entry-scroll'),
                          controller: _formScroll,
                          padding: EdgeInsets.fromLTRB(
                            20,
                            !widget.isReceiptReview ? 8 : 4,
                            20,
                            28,
                          ),
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 10,
                              children: [
                                Expanded(
                                  child: _field(
                                    'Where',
                                    _textInput(
                                      _merchant,
                                      'Type',
                                      key: const Key('receipt-merchant'),
                                      filled: true,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 110,
                                  child: _field(
                                    'Date',
                                    _selector(
                                      '${homeMonths[_date.month - 1]} ${_date.day}',
                                      _pickDate,
                                      key: const Key('receipt-date'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(
                              height: !widget.isReceiptReview
                                  ? 16
                                  : 12,
                            ),
                            _field(
                              'Paid with',
                              CompositedTransformTarget(
                                key: _paymentAnchor,
                                link: _paymentLink,
                                child: _paymentField(
                                  key: const Key('receipt-payment'),
                                ),
                              ),
                            ),
                            SizedBox(
                              height: !widget.isReceiptReview
                                  ? 20
                                  : 16,
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Items', style: AppTypography.heading3),
                                if (widget.isReceiptReview)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTokens.surface,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '✦ AI sorted',
                                      style: AppTypography.labelSmall.copyWith(
                                        color: AppTokens.textAccent,
                                      ),
                                    ),
                                  )
                                else
                                  Flexible(
                                    child: Text(
                                      'Each item gets its own category',
                                      textAlign: TextAlign.right,
                                      style: AppTypography.caption.copyWith(
                                        color: AppTokens.textSecondary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            SizedBox(
                              height: !widget.isReceiptReview
                                  ? 16
                                  : 12,
                            ),
                            for (final item in _items) ...[
                              _itemCard(item),
                              if (widget.isReceiptReview)
                                const SizedBox(height: 12),
                            ],
                            if (!widget.isReceiptReview)
                              const SizedBox(height: 16),
                            InkWell(
                              key: const Key('receipt-add-item'),
                              borderRadius: BorderRadius.circular(16),
                              onTap: () =>
                                  setState(() => _items.add(_ItemDraft())),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Center(
                                  child: Text(
                                    '+ Add item',
                                    style: AppTypography.bodyLargeStrong
                                        .copyWith(color: AppTokens.brandPurple),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 16,
                              ),
                              decoration: BoxDecoration(
                                color: AppTokens.surface,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Column(
                                children: [
                                  _taxRow('Tax', _tax, 'receipt-tax'),
                                  _taxRow('Tip', _tip, 'receipt-tip'),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      spacing: 6,
                                      children: [
                                        const AppIcon(
                                          AppIconData.discountPercentCircle,
                                          size: 16,
                                        ),
                                        Flexible(
                                          child: Text(
                                            'Saved under Tax & Tip automatically',
                                            style: AppTypography.caption
                                                .copyWith(
                                                  color:
                                                      AppTokens.textSecondary,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            InkWell(
                              key: const Key('receipt-note'),
                              onTap: _editNote,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  0,
                                  16,
                                  16,
                                  16,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      'Note',
                                      style: AppTypography.bodyLarge.copyWith(
                                        color: AppPalette.neutral600,
                                      ),
                                    ),
                                    const SizedBox(width: 20),
                                    Expanded(
                                      child: Text(
                                        _memo.isEmpty ? 'Add a note' : _memo,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.right,
                                        style: AppTypography.bodyLarge.copyWith(
                                          color: AppTokens.textSecondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const AppIcon(
                                      AppIconData.chevronRight,
                                      size: 16,
                                      color: AppTokens.textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Padding(
                              padding: const EdgeInsets.only(top: 4, right: 32),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                spacing: AppSpacing.sm,
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Total · $_count ${_count == 1 ? 'item' : 'items'}',
                                      style: AppTypography.bodyLargeStrong
                                          .copyWith(color: AppPalette.neutral600),
                                    ),
                                  ),
                                  Text(
                                    _money(_total),
                                    key: const Key('receipt-total'),
                                    style: AppTypography.heading2.copyWith(
                                      color: _receiptMismatch ? AppTokens.statusDanger : null,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (widget.footer case final footer?) ...[
                              const SizedBox(height: 16),
                              // 저장 요청이 끝날 때까지 같은 거래를 삭제할 수 없다.
                              AbsorbPointer(absorbing: _saving, child: footer),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 28,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                AppTokens.background.withValues(alpha: 0),
                                AppTokens.background,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: AppSpacing.xl,
                      right: AppSpacing.xl,
                      bottom: AppSpacing.sm,
                      child: IgnorePointer(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: _showReceiptVerification
                              ? _ReceiptVerificationToast(
                                  key: ValueKey(_receiptVerificationMessage),
                                  message: _receiptVerificationMessage!,
                                  isError: _receiptMismatch,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_activeAmountItem != null)
                TextFieldTapRegion(
                  child: Material(
                    color: AppTokens.surface,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          key: const Key('receipt-amount-minus'),
                          onPressed: _saving
                              ? null
                              : () => setState(() {
                                  final item = _activeAmountItem!;
                                  _setAmountSign(
                                    item,
                                    !item.amount.text.startsWith('-'),
                                  );
                                  _amountChanged(item);
                                }),
                          child: const Text(
                            '−',
                            semanticsLabel: 'Toggle negative amount',
                          ),
                        ),
                        TextButton(
                          onPressed: () => FocusScope.of(context).unfocus(),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: !widget.isReceiptReview
                      ? const EdgeInsets.fromLTRB(20, 12, 20, 12)
                      : const EdgeInsets.fromLTRB(20, 10, 20, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_failed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Unable to save. Please try again.',
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppTokens.statusDanger,
                            ),
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: FilledButton(
                          key: const Key('receipt-save'),
                          onPressed: _valid && !_saving ? _save : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: widget.isReceiptReview || widget.isExpenseEdit
                                ? AppTokens.brandPurple
                                : AppTokens.brandLime,
                            foregroundColor: widget.isReceiptReview || widget.isExpenseEdit
                                ? AppTokens.textInverse
                                : AppTokens.textPrimary,
                            disabledBackgroundColor: AppTokens.borderSubtle,
                            disabledForegroundColor: AppTokens.textSecondary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            textStyle: AppTypography.heading3,
                          ),
                          child: Text(
                            _saving
                                ? 'Saving...'
                                : !widget.isReceiptReview
                                ? widget.saveLabel
                                : '${widget.saveLabel} ${_money(_total)}',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_categoryItem case final item?) ...[
          const Positioned.fill(
            child: ColoredBox(
              key: Key('receipt-category-dim'),
              color: Color(0x73000000),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            child: CompositedTransformFollower(
              link: item.categoryLink,
              showWhenUnlinked: false,
              child: IgnorePointer(
                child: SizedBox(
                  width: _categoryWidth,
                  child: _categoryChip(
                    item,
                    key: const Key('receipt-category-highlight'),
                  ),
                ),
              ),
            ),
          ),
        ],
        if (_paymentOpen) ...[
          const Positioned.fill(
            child: ColoredBox(
              key: Key('receipt-payment-dim'),
              color: Color(0x73000000),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            child: CompositedTransformFollower(
              link: _paymentLink,
              showWhenUnlinked: false,
              child: IgnorePointer(
                child: SizedBox(
                  width: _paymentWidth,
                  child: _paymentField(
                    key: const Key('receipt-payment-highlight'),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _categoryInput(_ItemDraft item, {Key? key}) =>
      CompositedTransformTarget(
        key: item.categoryAnchor,
        link: item.categoryLink,
        child: _categoryChip(item, key: key),
      );

  Widget _categoryChip(_ItemDraft item, {Key? key}) {
    final category =
        item.category ??
        ItemCategory.fromLabel(widget.categories[item.categoryId]);
    final label = item.category?.label ?? widget.categories[item.categoryId];
    final isEtc =
        widget.isReceiptReview && category == ItemCategory.etc;
    return Material(
      color: label != null || identical(_categoryItem, item)
          ? AppTokens.surface
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: key,
        onTap: () => _pickCategory(item),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (category != null && !isEtc) ...[
                AppIcon(category.icon, size: 16, color: AppPalette.neutral600),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label ?? '+ Choose category',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMediumStrong.copyWith(
                    color: isEtc ? AppTokens.textAccent : AppPalette.neutral600,
                  ),
                ),
              ),
              if (label != null) ...[
                const SizedBox(width: 6),
                AppIcon(
                  AppIconData.chevronDown,
                  size: 16,
                  color: isEtc ? AppTokens.brandPurple : AppTokens.textDisabled,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _paymentField({Key? key}) => _selector(
    _method?.name ?? '+ Add card',
    _pickMethod,
    key: key,
    placeholder: _method == null,
    leading: _method == null ? null : PaymentMethodDot(color: _method!.color),
  );

  Widget _field(String label, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Text(
        label,
        style: AppTypography.bodyMediumStrong.copyWith(
          color: AppTokens.textSecondary,
        ),
      ),
      child,
    ],
  );

  Widget _selector(
    String label,
    VoidCallback onTap, {
    bool placeholder = false,
    Key? key,
    Widget? leading,
  }) => Material(
    color: AppTokens.surface,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            if (leading != null) ...[leading, const SizedBox(width: 8)],
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyLargeStrong.copyWith(
                  color: placeholder
                      ? AppTokens.textDisabled
                      : AppTokens.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const SizedBox(
              width: 11,
              height: 16,
              child: Align(
                alignment: Alignment.centerLeft,
                child: OverflowBox(
                  minWidth: 16,
                  maxWidth: 16,
                  child: AppIcon(
                    AppIconData.chevronRight,
                    size: 16,
                    color: AppTokens.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _textInput(
    TextEditingController controller,
    String hint, {
    Key? key,
    bool filled = false,
    bool money = false,
    bool strong = true,
    _ItemDraft? amountItem,
  }) {
    final baseStyle = strong
        ? AppTypography.bodyLargeStrong
        : AppTypography.bodyLarge;
    final originalCents = amountItem != null
        ? amountItem.initialAmountCents
        : identical(controller, _tax)
        ? widget.initialValue?.taxCents
        : identical(controller, _tip)
        ? widget.initialValue?.tipCents
        : null;
    final changedAmount = money && _receiptMismatch &&
        (originalCents == null || _cents(controller.text) != originalCents);
    final style = baseStyle.copyWith(
      color: changedAmount ? AppTokens.statusDanger : null,
    );
    final field = TextField(
      key: key,
      controller: controller,
      keyboardType: money ? TextInputType.number : TextInputType.text,
      inputFormatters: money
          ? [amountItem == null ? _moneyFormat : _signedMoneyFormat]
          : null,
      textAlign: money ? TextAlign.right : TextAlign.left,
      textInputAction: TextInputAction.done,
      onChanged: (_) => setState(() {
        if (amountItem != null) _amountChanged(amountItem);
        if (money && amountItem == null) _updateReceiptVerification();
      }),
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      cursorColor: AppTokens.brandPurple,
      style: style,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle:
            (strong ? AppTypography.bodyLargeStrong : AppTypography.bodyLarge)
                .copyWith(
                  color: strong
                      ? AppTokens.textDisabled
                      : AppTokens.textSecondary,
                ),
        prefixText: money && controller.text.isNotEmpty
            ? controller.text.startsWith('-')
                  ? '-'
                  : '\$'
            : null,
        prefixStyle: AppTypography.bodyLargeStrong.copyWith(
          color: changedAmount ? AppTokens.statusDanger : null,
        ),
        isDense: true,
        filled: filled,
        fillColor: AppTokens.surface,
        contentPadding: filled
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
            : EdgeInsets.zero,
        border: filled
            ? OutlineInputBorder(
                borderSide: BorderSide.none,
                borderRadius: BorderRadius.circular(12),
              )
            : InputBorder.none,
      ),
    );
    if (!money) return field;

    // prefixText는 입력 영역의 왼쪽에 고정되므로, 금액 전체 너비만큼만
    // 입력란을 잡아 달러 기호와 오른쪽 정렬된 숫자가 붙어 있게 한다.
    final painter = TextPainter(
      text: TextSpan(
        text: controller.text.isEmpty
            ? hint
            : controller.text.startsWith('-')
            ? '-\$${controller.text.substring(1)}'
            : '\$${controller.text}',
        style: style,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width + 2; // 커서 공간
    painter.dispose();
    final aligned = Align(
      alignment: Alignment.centerRight,
      child: SizedBox(width: width, child: field),
    );
    if (amountItem == null) return aligned;
    return Focus(
      onFocusChange: (focused) {
        if (!mounted) return;
        setState(() {
          if (focused) {
            _activeAmountItem = amountItem;
          } else if (identical(_activeAmountItem, amountItem)) {
            _activeAmountItem = null;
          }
        });
      },
      child: aligned,
    );
  }

  Widget _itemCard(_ItemDraft item) {
    final index = _items.indexOf(item);
    return Padding(
      key: ObjectKey(item),
      padding: !widget.isReceiptReview
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
          : const EdgeInsets.fromLTRB(16, 8, 2, 8),
      child: Column(
        spacing: 10,
        children: [
          Row(
            children: [
              Expanded(
                child: _textInput(
                  item.name,
                  'Item name',
                  key: ValueKey('receipt-item-name-$index'),
                  strong: widget.isReceiptReview || widget.isExpenseEdit,
                ),
              ),
              if (widget.isReceiptReview || (widget.isExpenseEdit && _items.length > 1))
                IconButton(
                  tooltip: 'Remove item',
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  padding: const EdgeInsets.all(4),
                  style: IconButton.styleFrom(
                    backgroundColor: AppTokens.surface,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: widget.isExpenseEdit
                      ? Transform.rotate(
                          angle: pi / 4,
                          child: const AppIcon(AppIconData.add1, size: 16, color: AppTokens.textPrimary),
                        )
                      : const AppIcon(AppIconData.delete1, size: 20),
                  onPressed: () {
                    setState(() {
                      _items.remove(item);
                      _updateReceiptVerification();
                    });
                    item.dispose();
                  },
                )
              else if (_items.length > 1)
                IconButton(
                  tooltip: 'Remove item',
                  visualDensity: VisualDensity.compact,
                  icon: const AppIcon(
                    AppIconData.delete1,
                    size: 16,
                    color: AppTokens.textSecondary,
                  ),
                  onPressed: () {
                    setState(() {
                      _items.remove(item);
                      _updateReceiptVerification();
                    });
                    item.dispose();
                  },
                ),
            ],
          ),
          Padding(
            padding: EdgeInsets.only(
              right: !widget.isReceiptReview ? 16 : 28,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _categoryInput(
                      item,
                      key: ValueKey('receipt-item-category-$index'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 90,
                  child: _textInput(
                    item.amount,
                    '\$0.00',
                    key: ValueKey('receipt-item-amount-$index'),
                    money: true,
                    amountItem: item,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _taxRow(String label, TextEditingController controller, String key) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: AppTypography.bodyLarge.copyWith(
                color: AppPalette.neutral600,
              ),
            ),
            Container(
              width: controller.text.length > 5 ? 110 : 68,
              padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
              decoration: BoxDecoration(
                color: AppTokens.background,
                borderRadius: BorderRadius.circular(8),
              ),
              child: _textInput(
                controller,
                '\$0.00',
                key: ValueKey(key),
                money: true,
              ),
            ),
          ],
        ),
      );
}

/// 합계 확인 결과의 색·아이콘·정렬을 공유하는 토스트 레이아웃.
class _ReceiptVerificationToast extends StatelessWidget {
  const _ReceiptVerificationToast({
    super.key,
    required this.message,
    required this.isError,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final foreground = isError ? AppTokens.textInverse : AppTokens.textPrimary;
    return Semantics(
      key: const Key('receipt-verification-toast'),
      liveRegion: true,
      child: Material(
        color: isError ? AppTokens.statusDanger : const Color(0xFF70D9F3),
        elevation: isError ? 4 : 0,
        shadowColor: AppComponentColors.shadowNeutral.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: isError
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              Padding(
                padding: EdgeInsets.only(top: isError ? AppSpacing.xs : 0),
                child: AppIcon(
                  isError ? AppIconData.cloudWarning : AppIconData.check,
                  size: 16,
                  strokeWidth: 1,
                  color: foreground,
                ),
              ),
              Flexible(
                fit: isError ? FlexFit.tight : FlexFit.loose,
                child: Text(
                  message,
                  textAlign: isError ? TextAlign.start : TextAlign.center,
                  style: AppTypography.bodyMediumStrong.copyWith(color: foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 음수의 첫 글자를 같은 길이의 달러 기호로 그린다. 필드의 접두사 '-'와
/// 합쳐 '-$'로 표시하면서 실제 값과 커서 위치는 '-12.34' 기준으로 유지한다.
class _ItemAmountController extends TextEditingController {
  _ItemAmountController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final span = super.buildTextSpan(
      context: context,
      style: style,
      withComposing: withComposing,
    );
    if (!text.startsWith('-')) return span;
    TextSpan display(TextSpan value) => TextSpan(
      text: value.text?.replaceFirst('-', '\$'),
      style: value.style,
      children: value.children
          ?.map((child) => child is TextSpan ? display(child) : child)
          .toList(),
    );
    return display(span);
  }
}

class _ItemDraft {
  _ItemDraft([ManualTransactionItem? initial])
    : id = initial?.id,
      initialAmountCents = initial?.amountCents,
      name = TextEditingController(text: initial?.name ?? ''),
      amount = _ItemAmountController(
        text: initial == null
            ? ''
            : _ReceiptEditorState._decimal(initial.amountCents),
      ),
      categoryId = initial?.categoryId;

  final String? id;
  final int? initialAmountCents;
  final TextEditingController name, amount;
  String? categoryId;
  ItemCategory? category;
  final categoryAnchor = GlobalKey();
  final categoryLink = LayerLink();
  void dispose() {
    name.dispose();
    amount.dispose();
  }
}
