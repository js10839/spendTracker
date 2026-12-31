// KO: 홈 달력·검색·선택 날짜의 거래를 조립하고 결제수단 필터, 기간 이동, 거래 변경 후 갱신을 연결한다. | EN: Coordinates the Home calendar, search, and selected day's transactions, including filters, period navigation, and refresh after edits.

import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../calendar/calendar_access.dart';
import '../calendar/calendar_controller.dart';
import '../models/calendar_models.dart';
import '../core/date_only.dart';
import '../design_system/components.dart';
import '../design_system/typography.dart';
import '../models/manual_transaction.dart';
import '../models/transaction_search.dart';
import '../navigation/expense_changes.dart';
import '../navigation/main_tab_navigation.dart';
import '../navigation/main_tab_switch.dart';
import '../navigation/main_tab_shell.dart';
import '../navigation/wallet_changes.dart';
import '../navigation/income_changes.dart';
import 'home_format.dart';
import 'expense_edit_page.dart';
import '../design_system/tokens.dart';
import 'widgets/home_calendar.dart';
import 'widgets/home_header.dart';
import 'widgets/home_loading_details.dart';
import 'home_transaction_data.dart';
import 'home_transaction_models.dart';
import 'widgets/home_search_results.dart';
import 'widgets/expense_delete_dialog.dart';
import 'widgets/home_transaction_section.dart';
import 'widgets/home_filter_sheet.dart';
import 'widgets/home_month_sheet.dart';
import 'widgets/home_note_sheet.dart';
import 'widgets/income_confirmation_dialog.dart';
import '../notifications/card_reminders.dart';
import '../auth/auth_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.isMember = false, this.onDashboard, this.onProfile});

  final bool isMember;
  final Future<Object?> Function(bool fromHome)? onDashboard;
  final Future<Object?> Function()? onProfile;

  @override
  /// 날짜와 카드별 보기 상태를 유지한다.
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  CalendarController? _calendarController;
  StreamSubscription<CalendarState>? _calendarSubscription;
  CalendarState? _calendarState;
  Map<String, String> _categories = {};
  bool _calendarOpening = false;
  bool _calendarOpenFailed = false;
  bool _walletRefreshPending = false;
  TransactionSearchResult? _searchResult;
  Timer? _searchTimer;
  int _searchRequest = 0;
  bool _searchLoading = false;
  bool _searchFailed = false;
  bool _deleteDialogOpen = false;
  String? _searchPeriodKey;
  String? _searchTransactionId;
  late DateTime _month = DateTime(_selectedDate.year, _selectedDate.month);
  DateTime _selectedDate = DateUtils.dateOnly(DateTime.now());
  int _view = 1;
  HomeTotalMode _totalMode = HomeTotalMode.spending;
  bool _showSearch = false;
  int _searchCategory = 0;
  bool _expanded = false;
  bool _waitingForDayExpansion = false;
  ({BuildContext row, bool isLast})? _transactionExpansionTarget;
  final Set<int> _expandedTransactions = {};
  bool _filterOpen = false;
  bool _monthPickerOpen = false;
  bool _showAddTooltip = false;
  bool _showSwipeHint = !_swipeHintShownThisRun;
  final LayerLink _filterLink = LayerLink();
  final LayerLink _monthLink = LayerLink();
  final GlobalKey _filterAnchorKey = GlobalKey();
  final GlobalKey _monthAnchorKey = GlobalKey();
  double _monthControlWidth = 0;
  double _filterControlWidth = 0;
  final TextEditingController _search = TextEditingController();
  final ScrollController _calendarScroll = ScrollController();
  final GlobalKey _daySummaryAnchor = GlobalKey();
  final GlobalKey _searchTransactionAnchor = GlobalKey();
  final GlobalKey<AppCalendarPagerState> _calendarPagerKey = GlobalKey<AppCalendarPagerState>();

  static const _calendarBottomGap = AppSpacing.md;
  static const _addTooltipSeenKey = 'home_add_tooltip_seen';
  static bool _swipeHintShownThisRun = false;

  @override
  void initState() {
    super.initState();
    walletRevision.addListener(_walletDidChange);
    incomeRevision.addListener(_refreshCalendar);
    expenseRevision.addListener(_refreshCalendar);
    CardReminders.instance.cardTaps.addListener(_onCardReminderTap);
    _showFirstVisitTooltip();
    // TODO: 수입 회차별로 Not yet 후 24시간이 지난 다음 홈 진입 시 한 번 더 확인하고, 이후에는 수동 확인하도록 처리한다.
    if (widget.isMember) _openCalendar();
  }

  /// 결제수단 저장이 완료되면 유지 중인 회원 달력을 갱신한다.
  void _walletDidChange() {
    if (!widget.isMember || MainTabScope.maybeOf(context) == null) return;
    _refreshCalendar();
  }

  /// 현재 기간과 필터를 유지하면서 서버에서 집계를 다시 읽는다.
  void _refreshCalendar() {
    if (!widget.isMember) return;
    if (_calendarController == null) { _walletRefreshPending = true; return; }
    unawaited(_calendarController!.refresh());
  }

  /// 이미 열린 홈에도 알림의 카드 필터를 적용한다.
  void _onCardReminderTap() {
    if (!widget.isMember) return;
    final homeRoute = ModalRoute.of(context);
    if (homeRoute != null) Navigator.of(context).popUntil((route) => route == homeRoute);
    unawaited(_applyPendingCardReminder());
  }

  /// 콜드 스타트와 실행 중 알림이 기존 달력 필터를 공유한다.
  Future<void> _applyPendingCardReminder() async {
    final controller = _calendarController;
    final userId = AuthService.instance.currentUserId;
    if (!widget.isMember || userId == null || controller == null || controller.state.period == null) return;
    final cardId = CardReminders.instance.takePendingCard(userId);
    if (cardId == null || !controller.state.cards.any((card) => card.id == cardId)) return;
    setState(() { _expanded = false; _expandedTransactions.clear(); _searchTransactionId = null; });
    await controller.selectCard(cardId);
  }

  /// 회원의 가계부를 조회하고 달력 상태 변경을 구독한다.
  Future<void> _openCalendar() async {
    setState(() { _calendarOpening = true; _calendarOpenFailed = false; });
    try {
      final access = CalendarAccess.instance;
      if (access == null) throw StateError('Calendar API is not configured');
      final categories = await access.loadCategoryNames();
      final controller = await access.open();
      if (!mounted) { controller.dispose(); return; }
      final initialPeriod = controller.state.period;
      if (initialPeriod != null) unawaited(CardReminders.instance.sync(cached: [initialPeriod]).catchError((Object _) {}));
      await _calendarSubscription?.cancel();
      if (!mounted) { controller.dispose(); return; }
      _calendarController?.dispose();
      _calendarController = controller;
      if (_walletRefreshPending) {
        _walletRefreshPending = false;
        await controller.refresh();
        if (!mounted) return;
      }
      _calendarSubscription = controller.changes.listen((state) {
        if (!mounted) return;
        setState(() => _calendarState = state);
        if (_showSearch && _search.text.trim().isNotEmpty) {
          if (state.isLoading) {
            _invalidateSearch();
          } else if (state.error == null && state.window != null) {
            final key = '${state.window!.start}/${state.window!.endInclusive}/${state.selectedCardId}';
            if (_searchPeriodKey != key) _scheduleSearch();
          }
        }
      });
      await _applyPendingCardReminder();
      if (!mounted) return;
      setState(() { _categories = categories; _calendarState = controller.state; _calendarOpening = false; });
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) unawaited(_showDuePaychecks()); });
    } catch (_) {
      if (mounted) setState(() { _calendarOpenFailed = true; _calendarOpening = false; });
    }
  }

  /// 달력의 선택 기간과 무관하게 예정일이 지난 급여를 한 번씩 확인한다.
  Future<void> _showDuePaychecks() async {
    final access = CalendarAccess.instance;
    final controller = _calendarController;
    if (access == null || controller == null) return;
    try {
      final today = calendarDate(DateTime.now());
      final plans = (await access.loadIncomePlans(controller.ledgerId)).where((plan) => plan.type == 'paycheck' && !plan.displayDate.isAfter(today)).toList()
        ..sort((a, b) => a.displayDate.compareTo(b.displayDate));
      for (final plan in plans) {
        if (!mounted) return;
        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          barrierColor: Colors.black.withValues(alpha: .45),
          builder: (_) => IncomeConfirmationDialog(
            plan: plan,
            onConfirm: () => access.confirmIncomePlan(controller.ledgerId, plan),
            onConfirmAmount: (cents) => access.confirmIncomePlan(controller.ledgerId, plan, amountCents: cents),
          ),
        );
        if (!mounted) return;
        if (confirmed == true) notifyIncomeChanged();
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md), content: const Text('Unable to check upcoming income.'), action: SnackBarAction(label: 'Retry', onPressed: _showDuePaychecks)));
    }
  }

  /// 회원 필터 색상은 서버가 저장한 결제수단 색상을 사용한다.
  Color _memberBackground(CalendarState state) {
    final methods = state.paymentMethods.where((method) => method.id == state.selectedCardId);
    if (methods.isEmpty || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(methods.first.color)) return AppTokens.brandPurple;
    return Color(int.parse('FF${methods.first.color.substring(1)}', radix: 16));
  }

  /// 서버의 사이클 범위를 월 전환 컨트롤에 표시한다.
  String _memberRangeLabel(CalendarState state) {
    final start = state.window!.start;
    final end = state.window!.endInclusive;
    if (start.year == end.year && start.month == end.month) return '${homeMonths[start.month - 1]} ${start.year}';
    if (start.year == end.year) return '${homeMonths[start.month - 1]} - ${homeMonths[end.month - 1]} ${end.year}';
    return '${homeMonths[start.month - 1]} ${start.year} - ${homeMonths[end.month - 1]} ${end.year}';
  }

  /// 데이터 조회 실패 시 기존 버튼으로 다시 시도한다.
  Widget _calendarError(VoidCallback retry) => Center(child: Padding(padding: const EdgeInsets.all(AppSpacing.lg), child: Column(mainAxisSize: MainAxisSize.min, children: [Text('Unable to load your calendar.', style: AppTypography.bodyMedium), const SizedBox(height: AppSpacing.md), AppButton(label: 'Try again', onPressed: retry)])));

  /// 대기 중인 검색과 이전 결과가 새 조건에 반영되지 않게 한다.
  void _invalidateSearch() {
    _searchTimer?.cancel();
    _searchRequest++;
    _searchResult = null;
    _searchLoading = false;
    _searchFailed = false;
    _searchPeriodKey = null;
    _searchTransactionId = null;
  }

  /// 입력이 잠시 멈춘 뒤 현재 달력 기간과 결제수단을 검색한다.
  void _scheduleSearch() {
    _invalidateSearch();
    final state = _calendarState;
    final query = _search.text.trim();
    if (!widget.isMember || !_showSearch || query.isEmpty || state?.window == null || state!.isLoading || state.error != null) return;
    final key = '${state.window!.start}/${state.window!.endInclusive}/${state.selectedCardId}';
    _searchPeriodKey = key;
    final request = _searchRequest;
    setState(() => _searchLoading = true);
    _searchTimer = Timer(const Duration(milliseconds: 300), () async {
      try {
        final result = await CalendarAccess.instance!.searchTransactions(_calendarController!.ledgerId, state.window!.start, state.window!.endInclusive, query, state.selectedCardId);
        if (!mounted || request != _searchRequest) return;
        setState(() { _searchResult = result; _searchLoading = false; });
      } catch (_) {
        if (!mounted || request != _searchRequest) return;
        setState(() { _searchLoading = false; _searchFailed = true; });
      }
    });
  }

  /// 검색 거래 ID와 달력 거래의 결제수단을 연결한다.
  Map<String, Color> _searchMethodColors(CalendarState state) {
    final colors = {for (final method in state.historicalPaymentMethods) method.id: method.color};
    final result = <String, Color>{};
    for (final day in state.days.values) {
      for (final transaction in day.transactions) {
        final color = colors[transaction.paymentMethodId];
        if (color != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)) result[transaction.id] = Color(int.parse('FF${color.substring(1)}', radix: 16));
      }
    }
    return result;
  }

  /// 이번 앱 실행 중에는 안내를 다시 표시하지 않는다.
  void _finishSwipeHint() {
    if (!_showSwipeHint) return;
    _swipeHintShownThisRun = true;
    setState(() => _showSwipeHint = false);
  }

  /// 홈을 유지한 채 탭을 전환해 중복 화면과 지갑 갱신 누락을 막는다.
  Future<void> _openMainTab(int index) async {
    final shell = MainTabScope.maybeOf(context);
    if (shell != null) { shell.select(index); return; }
    var destination = index;
    var fromHome = true;
    while (destination == 1 || destination == 3 || destination == 4) {
      if (!mounted) return;
      final result = await switch (destination) {
        1 => widget.onDashboard?.call(fromHome),
        3 => context.push<Object?>('/wallet', extra: widget.isMember),
        _ => widget.onProfile?.call() ??
            context.push<Object?>('/profile', extra: widget.isMember),
      };
      if (!mounted) return;
      final walletChanged = (destination == 3 || destination == 1) &&
          (result == true || (result is MainTabSwitch && result.walletChanged));
      if (walletChanged && widget.isMember) {
        await _calendarController?.refresh();
      }
      destination = result is MainTabSwitch ? result.index : -1;
      fromHome = false;
    }
  }

  /// 기기에 첫 표시 여부를 저장해 안내 말풍선이 다시 뜨지 않게 한다.
  Future<void> _showFirstVisitTooltip() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted || (preferences.getBool(_addTooltipSeenKey) ?? false)) return;
    setState(() => _showAddTooltip = true);
  }

  /// 안내를 닫은 시점에만 기기에 표시 완료를 기록한다.
  Future<void> _dismissAddTooltip() async {
    if (!_showAddTooltip) return;
    setState(() => _showAddTooltip = false);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_addTooltipSeenKey, true);
  }

  @override
  /// 검색 입력 컨트롤러를 화면과 함께 정리한다.
  void dispose() {
    walletRevision.removeListener(_walletDidChange);
    incomeRevision.removeListener(_refreshCalendar);
    expenseRevision.removeListener(_refreshCalendar);
    CardReminders.instance.cardTaps.removeListener(_onCardReminderTap);
    _searchTimer?.cancel();
    _searchRequest++;
    unawaited(_calendarSubscription?.cancel());
    _calendarController?.dispose();
    _search.dispose();
    _calendarScroll.dispose();
    super.dispose();
  }

  @override
  /// 선택 카드의 색을 상태 표시줄과 홈 헤더에 함께 적용한다.
  Widget build(BuildContext context) {
    final state = _calendarState;
    final hasMatchingPeriod = state?.hasMatchingPeriod == true;
    final loading = widget.isMember && !hasMatchingPeriod &&
        (_calendarOpening || state?.isLoading == true);
    if (widget.isMember && !loading) {
      if (_calendarOpenFailed || state == null) return Scaffold(body: _calendarError(_openCalendar));
      if (state.period == null) return Scaffold(body: _calendarError(_calendarController!.refresh));
    }
    final month = state?.selectedDate ?? _month;
    final methods = state?.paymentMethods.where((method) => method.id == state.selectedCardId);
    final color = switch (_totalMode) {
      HomeTotalMode.spending => state == null ? AppTokens.brandPurple : _memberBackground(state),
      HomeTotalMode.net => Colors.black,
      HomeTotalMode.income => AppPalette.lime600,
    };
    // 서버가 집계한 날짜별 금액만 현재 조회 기간의 헤더 합계에 사용한다.
    final spending = state?.days.values.fold<int>(0, (total, day) => total + day.spendingCents) ?? 0;
    final income = state?.days.values.fold<int>(0, (total, day) => total + day.receivedIncomeCents) ?? 0;
    final header = HomeHeader(
      amount: spending,
      income: income,
      totalMode: _totalMode,
      onTotalTap: () => setState(() => _totalMode = HomeTotalMode.values[(_totalMode.index + 1) % HomeTotalMode.values.length]),
      view: _view,
      month: month,
      showSearch: _showSearch,
      search: _search,
      filterLink: _filterLink,
      monthLink: _monthLink,
      filterAnchorKey: _filterAnchorKey,
      monthAnchorKey: _monthAnchorKey,
      monthControlWidth: _monthControlWidth,
      onViewChanged: (value) => setState(() {
        _view = value;
        _expanded = false;
        _expandedTransactions.clear();
      }),
      onOpenFilter: loading ? null : _openFilter,
      onOpenMonthPicker: loading ? null : _openMonthPicker,
      onMoveMonth: loading ? null : (delta) {
        final pager = _calendarPagerKey.currentState;
        if (pager == null) { _moveMonth(delta); } else { pager.move(delta); }
      },
      onOpenSearch: () => setState(() => _showSearch = true),
      onCancelSearch: _cancelSearch,
      onSearchChanged: (_) { setState(() { _searchTransactionId = null; }); if (widget.isMember) _scheduleSearch(); },
      liveFilterName: methods?.firstOrNull?.name,
      liveRangeLabel: hasMatchingPeriod ? _memberRangeLabel(state!) : null,
      liveSpendingLabel: hasMatchingPeriod && state!.period!.mode == 'card' ? '${state.window!.start.month}/${state.window!.start.day} – ${state.window!.endInclusive.month}/${state.window!.endInclusive.day}' : null,
      hideTotals: state?.error != null,
      showTotalsSkeleton: loading,
      totalsEnabled: !loading && state?.error == null,
      searchEnabled: !loading,
      onLightBackground: widget.isMember ? ThemeData.estimateBrightnessForColor(color) == Brightness.light : null,
    );
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: AppTokens.background.withValues(alpha: 0),
        statusBarIconBrightness: ThemeData.estimateBrightnessForColor(color) == Brightness.light ? Brightness.dark : Brightness.light,
        statusBarBrightness: ThemeData.estimateBrightnessForColor(color) == Brightness.light ? Brightness.light : Brightness.dark,
      ),
      child: Listener(
        onPointerDown: (_) {
          if (_showAddTooltip) unawaited(_dismissAddTooltip());
          if (_showSwipeHint && _expanded && (state?.selectedDay?.transactions.isNotEmpty ?? false)) _finishSwipeHint();
        },
        child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: color,
        body: Stack(
          children: [
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Material(color: color, child: header),
                  Expanded(
                    child: Container(
                      key: const Key('home-calendar-sheet'),
                      decoration: const BoxDecoration(
                        color: AppTokens.background,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(AppRadius.xl),
                        ),
                      ),
                      child: _calendarBody(month: month, loading: loading),
                    ),
                  ),
                  Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.topCenter,
                    children: [
                      MainTabNavigation(
                        selectedIndex: 0,
                        isMember: widget.isMember,
                        onSelected: _openMainTab,
                        beforeAdd: _dismissAddTooltip,
                        entryData: (state == null || _calendarController == null) ? null : (
                          ledgerId: _calendarController!.ledgerId,
                          methods: state.paymentMethods,
                          categories: _categories,
                        ),
                      ),
                      if (_showAddTooltip && !loading && !_showSearch && keyboardInset == 0)
                        Positioned(
                          bottom: 56 + MediaQuery.paddingOf(context).bottom,
                          child: const IgnorePointer(
                            child: AppCalloutTooltip(
                              key: Key('home-add-tooltip'),
                              message: "Enter today's spending",
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (_showSearch && keyboardInset > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: keyboardInset,
                // 반투명 iOS 키보드 뒤로 달력과 하단 바가 비치지 않게 한다.
                child: const IgnorePointer(
                  child: ColoredBox(
                    key: Key('home-search-keyboard-backdrop'),
                    color: AppTokens.background,
                  ),
                ),
              ),
            if (_filterOpen || _monthPickerOpen) ...[
              const Positioned.fill(
                child: ColoredBox(color: AppTokens.overlayDim),
              ),
              if (_filterOpen)
                CompositedTransformFollower(
                  link: _filterLink,
                  showWhenUnlinked: false,
                  child: IgnorePointer(
                    child: SizedBox(width: _filterControlWidth, child: header.filterPill(
                      key: const Key('home-filter-highlight'),
                    )),
                  ),
                ),
              if (_monthPickerOpen)
                CompositedTransformFollower(
                  link: _monthLink,
                  showWhenUnlinked: false,
                  child: IgnorePointer(child: header.activeMonthSwitcher()),
                ),
            ],
          ],
        ),
      ),
      ),
    );
  }

  /// 취소 시 검색어를 지우고 기존 월 선택 헤더와 날짜 요약을 복원한다.
  void _cancelSearch() {
    FocusManager.instance.primaryFocus?.unfocus();
    _search.clear();
    _invalidateSearch();
    setState(() {
      _showSearch = false;
      _searchCategory = 0;
    });
  }

  /// 홈 달력과 검색 또는 거래 영역을 하나의 스크롤 화면에 배치한다.
  Widget _calendarBody({required DateTime month, required bool loading}) {
    final state = _calendarState;
    if (!loading && state?.error != null) return _calendarError(_calendarController!.refresh);
    final calendar = HomeCalendar(
      month: month,
      selectedDate: state?.selectedDate ?? _selectedDate,
      view: _view,
      showSearch: _showSearch,
      search: _search.text,
      onDateSelected: _selectDate,
      liveState: loading ? null : state,
      loading: loading,
      matchedDates: _searchResult?.dates ?? const {},
    );
    // 현재 달력과 같은 위젯으로 인접 기간을 표시한다.
    HomeCalendar? adjacent(CalendarPeriod? period, int delta) {
      if (widget.isMember && period == null) return null;
      final month = widget.isMember ? period!.window.start : DateTime(_month.year, _month.month + delta);
      final adjacentState = widget.isMember ? CalendarState(selectedDate: month, period: period, selectedCardId: period!.paymentMethodId) : null;
      return HomeCalendar(month: month, selectedDate: month, view: _view, showSearch: false, search: '', onDateSelected: (_) {}, liveState: adjacentState);
    }
    final previous = adjacent(state?.previousPeriod, -1);
    final next = adjacent(state?.nextPeriod, 1);
    return NotificationListener<ScrollStartNotification>(
      onNotification: (notification) {
        if (notification.dragDetails != null) {
          _waitingForDayExpansion = false;
          _transactionExpansionTarget = null;
        }
        return false;
      },
      child: ListView(
      controller: _calendarScroll,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        14,
        AppSpacing.xl,
        _calendarBottomGap,
      ),
      children: [
        if (loading)
          Semantics(
            key: const Key('home-calendar-skeleton'),
            label: 'Loading calendar',
            liveRegion: true,
            excludeSemantics: true,
            child: calendar,
          )
        else
          AppCalendarPager(
            key: _calendarPagerKey,
            current: calendar,
            currentHeight: calendar.gridHeight,
            previous: previous == null ? null : IgnorePointer(child: previous),
            previousHeight: previous?.gridHeight,
            next: next == null ? null : IgnorePointer(child: next),
            nextHeight: next?.gridHeight,
            onMove: _moveMonth,
          ),
        const SizedBox(height: AppSpacing.md),
        if (loading)
          HomeLoadingDetails(
            key: const Key('home-details-skeleton'),
            simple: _view == 0,
          )
        else if (widget.isMember && _showSearch && _search.text.trim().isNotEmpty && _searchLoading)
          const Center(child: CircularProgressIndicator())
        else if (widget.isMember && _showSearch && _search.text.trim().isNotEmpty && _searchFailed)
          Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text('Unable to search. Please try again.', style: AppTypography.bodyMedium), const SizedBox(height: AppSpacing.md), AppButton(label: 'Try again', onPressed: _scheduleSearch)]))
        else if (_showSearch && _search.text.trim().isNotEmpty && (!widget.isMember || _searchResult != null))
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          HomeSearchResults(
            search: _search.text,
            month: state?.selectedDate ?? _month,
            searchCategory: _searchCategory,
            onCategoryChanged: (value) =>
                setState(() => _searchCategory = value),
            result: _searchResult ?? const TransactionSearchResult.empty(),
            methodColors: widget.isMember ? _searchMethodColors(state!) : const {},
            rangeLabel: widget.isMember ? _memberRangeLabel(state!) : null,
            onItemTap: _openSearchTransaction,
          ),
          if (_searchTransactionId != null) ...[const SizedBox(height: AppSpacing.sm), _daySection(state)],
          ])
        else ...[
          calendar.legend(),
          const SizedBox(height: AppSpacing.sm),
          _daySection(state),
        ],
      ],
    ));
  }

  /// 검색 결과와 일반 달력이 같은 날짜별 거래 위젯을 사용한다.
  Widget _daySection(CalendarState? state) => KeyedSubtree(
    key: _daySummaryAnchor,
    child: NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) { _followExpansion(); return false; },
      child: SizeChangedLayoutNotifier(
        child: Material(
            type: MaterialType.transparency,
            child: HomeTransactionSection(
              selectedDate: widget.isMember ? state!.selectedDate : _selectedDate,
              transactions: state == null ? const [] : memberHomeTransactions(state.selectedDay, state.historicalPaymentMethods, _categories),
              isToday: DateUtils.isSameDay(state?.selectedDate ?? _selectedDate, DateTime.now()),
              noteEditable: true,
              view: _view,
              expanded: _expanded,
              expandedTransactions: _expandedTransactions,
              highlightTransactionId: _searchTransactionId,
              highlightTransactionKey: _searchTransactionAnchor,
              onExpand: () {
                setState(() => _expanded = true);
                _scrollToDaySummary();
              },
              onExpandedLayoutComplete: () {
                if (_waitingForDayExpansion) _followExpansion(finished: true);
              },
              onTransactionExpansionComplete: (row) {
                if (identical(_transactionExpansionTarget?.row, row)) _followExpansion(finished: true);
              },
              onCollapse: () => setState(() {
                _expanded = false;
                _waitingForDayExpansion = false;
                _transactionExpansionTarget = null;
                _expandedTransactions.clear();
              }),
              onCollapseAll: () => setState(() {
                _transactionExpansionTarget = null;
                _expandedTransactions.clear();
              }),
              onToggleTransaction: (index, row) => _toggleTransaction(
                index,
                row,
                isLast: index + 1 == state?.selectedDay?.transactions.length,
              ),
              onOpenNoteEditor: _openNoteEditor,
              onEditTransaction: _openEditExpense,
              onDeleteTransaction: _confirmDeleteTransaction,
              showSwipeHint: _showSwipeHint && _expanded,
              onSwipeHintFinished: _finishSwipeHint,
            ),
        ),
      ),
    ),
  );

  /// 선택한 거래 원본으로 공통 편집기를 열고 저장에 성공하면 집계를 갱신한다.
  Future<void> _openEditExpense(HomeTransactionData transaction) async {
    final controller = _calendarController;
    final access = CalendarAccess.instance;
    final state = controller?.state;
    final original = state?.selectedDay?.transactions.where((item) => item.id == transaction.id).firstOrNull;
    if (state == null || original == null || access == null) {
      showAppToast(context, message: 'Unable to open this expense. Please try again.');
      return;
    }
    final initial = memberExpenseDraft(original);
    final saved = await Navigator.of(context, rootNavigator: true).push<ManualTransaction>(
      MaterialPageRoute(builder: (_) => ExpenseEditPage(
        initial: initial,
        methods: state.paymentMethods,
        categories: _categories,
        onSave: (draft) => access.updateTransaction(original.ledgerId, original.id, draft),
      )),
    );
    if (!mounted || saved == null) return;
    setState(_expandedTransactions.clear);
    notifyExpenseChanged();
  }

  /// 홈에서 거래 삭제를 확인하고, 삭제 후 Undo를 안내한다.
  Future<void> _confirmDeleteTransaction(HomeTransactionData transaction) async {
    if (_deleteDialogOpen) return;
    final controller = _calendarController;
    final access = CalendarAccess.instance;
    if (controller == null || access == null) return;
    final transactionDate = controller.state.selectedDate;
    final dateLabel = '${homeMonths[transactionDate.month - 1]} ${transactionDate.day}';
    _deleteDialogOpen = true;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        barrierColor: AppTokens.overlayDim,
        builder: (_) => ExpenseDeleteDialog(
          description: '${transaction.merchant} · ${formatHomeMoney(transaction.cents)} on $dateLabel will be removed from your calendar and totals.',
          onDelete: () => access.deleteTransaction(controller.ledgerId, transaction.id),
        ),
      );
      if (!mounted || confirmed != true) return;
      setState(() {
        _expandedTransactions.clear();
        if (_searchTransactionId == transaction.id) _searchTransactionId = null;
      });
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md),
        padding: EdgeInsets.zero,
        backgroundColor: Colors.transparent,
        elevation: 0,
        duration: const Duration(seconds: 4),
        content: AppToast(message: '${transaction.merchant} deleted · ${transaction.itemCount} items', actionLabel: 'Undo', actionColor: AppTokens.brandLime, onAction: () {
          messenger.hideCurrentSnackBar();
          unawaited(_undoDeleteTransaction(transaction, controller.ledgerId, access));
        }),
      ));
      notifyExpenseChanged();
    } finally {
      _deleteDialogOpen = false;
    }
  }

  /// 삭제된 거래를 복구한 후 달력과 검색 결과를 다시 조회한다.
  Future<void> _undoDeleteTransaction(HomeTransactionData transaction, String ledgerId, CalendarAccess access) async {
    try {
      await access.undoDeleteTransaction(ledgerId, transaction.id);
      if (mounted) notifyExpenseChanged();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md), content: const Text('Unable to restore this expense.'), action: SnackBarAction(label: 'Retry', onPressed: () => _undoDeleteTransaction(transaction, ledgerId, access))));
    }
  }

  /// 검색 결과의 거래를 해당 날짜에서 찾아 펼치고 결과 목록은 유지한다.
  void _openSearchTransaction(DateTime date, String transactionId) {
    final controller = _calendarController;
    if (controller == null) return;
    controller.selectDate(date);
    final state = controller.state;
    final transactions = memberHomeTransactions(state.selectedDay, state.historicalPaymentMethods, _categories);
    final index = transactions.indexWhere((transaction) => transaction.id == transactionId);
    if (index < 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(behavior: SnackBarBehavior.floating, margin: EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md), content: Text('Unable to find this transaction.')));
      return;
    }
    setState(() {
      _selectedDate = date;
      _calendarState = state;
      _searchTransactionId = transactionId;
      _waitingForDayExpansion = false;
      _transactionExpansionTarget = null;
      _expanded = true;
      _expandedTransactions..clear()..add(index);
    });
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _searchTransactionAnchor.currentContext;
      if (mounted && target != null) Scrollable.ensureVisible(target, alignment: .3, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  /// 날짜를 고르면 펼친 거래 카드가 하단 탐색바 위로 보이도록 스크롤한다.
  void _selectDate(DateTime date) {
    if (widget.isMember) _calendarController!.selectDate(date);
    setState(() {
      _selectedDate = date;
      _expanded = true;
      _expandedTransactions.clear();
      _searchTransactionId = null;
    });
    if (_showSearch && _search.text.trim().isNotEmpty) return;
    _scrollToDaySummary();
  }

  /// 펼친 날짜 카드의 첫 거래가 탐색바 뒤에 가려지지 않게 스크롤한다.
  void _scrollToDaySummary() {
    _transactionExpansionTarget = null;
    _waitingForDayExpansion = true;
    _followExpansion();
  }

  /// 새로 펼친 거래만 자동 스크롤 대상으로 삼는다.
  void _toggleTransaction(int index, BuildContext? row, {required bool isLast}) {
    setState(() {
      final opening = !_expandedTransactions.remove(index);
      if (opening) _expandedTransactions.add(index);
      _waitingForDayExpansion = false;
      _transactionExpansionTarget = opening && row != null ? (row: row, isLast: isLast) : null;
    });
    _followExpansion();
  }

  /// 날짜 카드나 거래가 펼쳐지는 동안 화면 아래 가려진 만큼 스크롤한다.
  void _followExpansion({bool finished = false}) {
    final transaction = _transactionExpansionTarget;
    if (transaction == null && !_waitingForDayExpansion) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || transaction != _transactionExpansionTarget) return;
      if (transaction == null && !_waitingForDayExpansion) return;
      if (finished) {
        _waitingForDayExpansion = false;
        _transactionExpansionTarget = null;
      }
      if (!_calendarScroll.hasClients) return;
      final summary = _daySummaryAnchor.currentContext;
      final anchor = transaction?.row ?? summary;
      if (anchor == null || !anchor.mounted || (transaction != null && !_expanded)) return;
      final card = anchor.findRenderObject();
      final viewport = _calendarScroll.position.context.storageContext.findRenderObject();
      // 마지막 거래는 날짜 박스 안쪽 패딩까지 포함해 바깥 테두리를 맞춘다.
      final boundary = transaction?.isLast == true ? summary?.findRenderObject() : card;
      if (card is! RenderBox ||
          boundary is! RenderBox ||
          viewport is! RenderBox ||
          !card.hasSize ||
          !boundary.hasSize ||
          !viewport.hasSize) {
        return;
      }
      final cardBottom = boundary.localToGlobal(Offset(0, boundary.size.height)).dy;
      final viewportBottom = viewport.localToGlobal(Offset(0, viewport.size.height)).dy;
      final overflow = cardBottom - viewportBottom + _calendarBottomGap;
      // 긴 거래는 제목이 화면 위로 넘어가지 않는 선까지만 따라간다.
      final offset = transaction == null ? overflow : min(
        overflow,
        card.localToGlobal(Offset.zero).dy - viewport.localToGlobal(Offset.zero).dy - AppSpacing.sm,
      );
      if (offset > 0) _calendarScroll.jumpTo((_calendarScroll.offset + offset).clamp(0.0, _calendarScroll.position.maxScrollExtent));
    });
  }

  /// 거래 ID로 메모를 저장하고 성공한 뒤 현재 달력을 갱신한다.
  Future<void> _openNoteEditor(HomeTransactionData transaction) async {
    final controller = _calendarController;
    final access = CalendarAccess.instance;
    if (controller == null || access == null) return;
    final date = DateUtils.dateOnly(controller.state.selectedDate);
    final note = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: AppTokens.background.withValues(alpha: 0),
      barrierColor: AppTokens.overlayDim,
      builder: (context) => HomeNoteSheet(
        date: date,
        initialText: transaction.memo ?? '',
        onSave: (text) => access.updateTransactionMemo(controller.ledgerId, transaction.id, text),
      ),
    );
    if (!mounted || note == null) return;
    await controller.refresh();
  }

  /// 필터 시트를 열어 선택을 Show로 확정하고 버튼 강조를 닫는다.
  Future<void> _openFilter() async {
    final state = _calendarState;
    final methods = state?.paymentMethods ?? const <CalendarPaymentMethod>[];
    final initialSelection = methods.indexWhere((method) => method.id == state?.selectedCardId) + 1;
    final filterBox =
        _filterAnchorKey.currentContext!.findRenderObject()! as RenderBox;
    final filterBottom = filterBox
        .localToGlobal(Offset(0, filterBox.size.height))
        .dy;
    setState(() { _filterControlWidth = filterBox.size.width; _filterOpen = true; });
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTokens.background.withValues(alpha: 0),
      barrierColor: AppTokens.background.withValues(alpha: 0),
      builder: (context) => HomeFilterSheet(
        initialSelection: initialSelection,
        month: widget.isMember ? state!.selectedDate : _month,
        methods: methods,
        maxHeight: MediaQuery.sizeOf(context).height - filterBottom - 16,
      ),
    );
    if (!mounted) return;
    setState(() => _filterOpen = false);
    if (selected != null && widget.isMember) {
      setState(() { _expanded = false; _expandedTransactions.clear(); });
      await _calendarController!.selectCard(selected == 0 ? null : methods[selected - 1].id);
    }
  }

  /// 월 넘김 뒤 선택일을 같은 월의 첫날로 맞춘다.
  void _moveMonth(int delta) async {
    if (widget.isMember) {
      setState(() { _expanded = false; _expandedTransactions.clear(); });
      final controller = _calendarController!;
      final currentPeriod = controller.state.period;
      final currentCard = controller.state.selectedCardId;
      final adjacent = delta < 0 ? controller.state.previousPeriod : controller.state.nextPeriod;
      if (adjacent == null) {
        final ready = await controller.prepareAdjacent(forward: delta > 0);
        if (!mounted || !ready) return;
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || controller.state.period != currentPeriod || controller.state.selectedCardId != currentCard) return;
        final pager = _calendarPagerKey.currentState;
        if (pager != null) { await pager.move(delta); return; }
      }
      if (delta < 0) { await controller.previousPeriod(); } else { await controller.nextPeriod(); }
      return;
    }
    setState(() {
    _month = DateTime(_month.year, _month.month + delta);
    _selectedDate = DateTime(_month.year, _month.month, 1);
    _searchTransactionId = null;
    _expanded = false;
    _expandedTransactions.clear();
    });
  }

  /// 월 선택 시트를 열고 Done으로 확정한 월만 홈 달력에 반영한다.
  Future<void> _openMonthPicker() async {
    final monthBox =
        _monthAnchorKey.currentContext!.findRenderObject()! as RenderBox;
    final monthBottom = monthBox
        .localToGlobal(Offset(0, monthBox.size.height))
        .dy;
    setState(() {
      _monthControlWidth = monthBox.size.width;
      _monthPickerOpen = true;
    });
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTokens.background.withValues(alpha: 0),
      barrierColor: AppTokens.background.withValues(alpha: 0),
      builder: (context) => HomeMonthSheet(
        initialMonth: widget.isMember ? _calendarState!.selectedDate : _month,
        maxHeight: MediaQuery.sizeOf(context).height - monthBottom - 16,
      ),
    );
    if (!mounted) return;
    setState(() {
      _monthPickerOpen = false;
      if (picked != null && !widget.isMember) {
        _month = picked;
        _selectedDate = DateTime(picked.year, picked.month, 1);
        _expanded = false;
        _expandedTransactions.clear();
      }
    });
    if (picked != null && widget.isMember) {
      setState(() { _expanded = false; _expandedTransactions.clear(); });
      await _calendarController!.jumpToDate(picked);
    }
  }
}
