// KO: Dashboard 탭 전체를 조립하고 선택한 결제수단과 기간, 데이터 로딩, 스크롤 상태를 관리한다. | EN: Assembles the Dashboard tab and manages the selected payment method, date range, data loading, and scroll state.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/date_only.dart';
import '../data/dashboard/dashboard_repository.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../home/home_format.dart';
import '../home/widgets/home_month_sheet.dart';
import '../models/payment_method.dart';
import '../navigation/expense_changes.dart';
import '../navigation/main_tab_navigation.dart';
import '../navigation/main_tab_shell.dart';
import '../navigation/wallet_changes.dart';
import '../navigation/income_changes.dart';
import 'dashboard_analytics.dart';
import 'dashboard_motion.dart';
import 'dashboard_period_switch.dart';
import '../models/dashboard_models.dart';
import 'widgets/dashboard_analytics_skeleton.dart';
import 'widgets/dashboard_card_timeline.dart';
import 'widgets/dashboard_header.dart';

typedef _DashboardOverview = ({DashboardSummary summary, List<PaymentMethod> methods});
typedef _DashboardPeriodData = ({DashboardSummary summary, DateTime anchor, DashboardCycle? cycle, String? methodId});

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.isMember,
    this.referenceDate,
  });

  final bool isMember;
  final DateTime? referenceDate;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  PageController _carousel = PageController(keepPage: false);
  final _scroll = ScrollController();
  final _headerKey = GlobalKey();
  bool _lightStatusBar = false;
  bool _overscrollingTop = false;
  late Future<_DashboardOverview> _overview;
  late Future<_DashboardPeriodData> _displayPeriod;
  final _spendingYears = <int, Future<List<DashboardBucket>>>{};
  late Future<Map<DateTime, int>?> _income;
  late DateTime _anchor;
  PaymentMethod? _method;
  DateTime get _today => calendarDate(widget.referenceDate ?? DateTime.now());
  DateTime get _currentMonth => DateTime.utc(_today.year, _today.month);

  @override
  void initState() {
    super.initState();
    walletRevision.addListener(_sharedDataDidChange);
    incomeRevision.addListener(_sharedDataDidChange);
    expenseRevision.addListener(_sharedDataDidChange);
    _anchor = _currentMonth;
    _scroll.addListener(_updateStatusBar);
    _refreshData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 페이지 간격을 포함해 계산하면 선택 카드 양쪽 여백이 20px로 유지된다.
    final width = MediaQuery.sizeOf(context).width - MediaQuery.paddingOf(context).horizontal;
    final gutters = AppSpacing.xl * 2 - AppSpacing.md;
    final fraction = width > gutters ? (width - gutters) / width : 1.0;
    final previous = _carousel;
    if (fraction == previous.viewportFraction) return;
    _carousel = PageController(
      viewportFraction: fraction,
      initialPage: previous.hasClients ? previous.page?.round() ?? 0 : 0,
      keepPage: false,
    );
    previous.dispose();
  }

  @override
  void dispose() {
    walletRevision.removeListener(_sharedDataDidChange);
    incomeRevision.removeListener(_sharedDataDidChange);
    expenseRevision.removeListener(_sharedDataDidChange);
    _carousel.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// 다른 탭의 카드와 거래 변경을 대시보드 집계에도 반영한다.
  void _sharedDataDidChange() { if (widget.isMember && mounted) setState(_refreshData); }

  /// 헤더 위치에 맞춰 상태바를 바꾸고 상단 오버스크롤에만 보라색을 채운다.
  void _updateStatusBar() {
    final header = _headerKey.currentContext?.findRenderObject();
    final light = header is RenderBox && header.hasSize
        ? _scroll.offset >= header.size.height
        : _lightStatusBar;
    final overscrollingTop = _scroll.offset < _scroll.position.minScrollExtent;
    if (light != _lightStatusBar || overscrollingTop != _overscrollingTop) {
      setState(() {
        _lightStatusBar = light;
        _overscrollingTop = overscrollingTop;
      });
    }
  }

  /// 화면에 필요한 저장소가 설정되어 있지 않으면 기존 재시도 UI로 전달한다.
  DashboardRepository get _repository =>
      DashboardRepository.instance ?? (throw StateError('Dashboard API is not configured'));

  /// 달력 월의 첫날을 기간 식별자로 사용한다.
  DateTime _monthOf(DateTime date) => DateTime.utc(date.year, date.month);

  /// 이번 달 헤더 집계와 실제 Wallet 목록을 함께 준비한다.
  Future<_DashboardOverview> _loadOverview() async {
    if (!widget.isMember) {
      return (summary: const DashboardSummary.empty(), methods: const <PaymentMethod>[]);
    }
    final (summary, methods) = await (
      _repository.load(_today, month: _currentMonth),
      _repository.loadWallet(),
    ).wait;
    return (
      summary: summary,
      methods: [
        ...methods.where((method) => method.type == 'credit'),
        ...methods.where((method) => method.type == 'cash-like'),
      ],
    );
  }

  /// 현금 흐름의 반기 탐색은 All 연간 지출을 사용한다.
  Future<List<DashboardBucket>> _loadSpendingYear(int year, bool retry) {
    if (retry) _spendingYears.remove(year);
    return _spendingYears.putIfAbsent(year, () async {
      if (!widget.isMember) return const [];
      if (!retry && year == _currentMonth.year) return (await _overview).summary.yearly;
      return (await _repository.load(_today, month: DateTime.utc(year))).yearly;
    });
  }

  Future<Map<DateTime, int>?> _loadIncome() async {
    if (!widget.isMember) return const {};
    try {
      return await _repository.loadReceivedIncome(_today);
    } catch (_) {
      return null;
    }
  }

  /// 결제수단과 조회 기준일을 요청에 묶어 늦게 끝난 응답이 다른 카드를 덮지 않게 한다.
  void _loadSelectedPeriod() {
    final methodId = _method?.id;
    final anchor = _anchor;
    _displayPeriod = _overview.then((overview) async {
      final method = overview.methods.where((entry) => entry.id == methodId).firstOrNull;
      if (method != null) {
        final result = await _repository.loadPaymentPeriod(_today, method: method, anchor: anchor);
        return (summary: result.summary, anchor: anchor, cycle: result.cycle, methodId: method.id);
      }
      final month = methodId == null ? _monthOf(anchor) : _currentMonth;
      final summary = month == _currentMonth || !widget.isMember
          ? overview.summary
          : await _repository.load(_today, month: month);
      return (summary: summary, anchor: month, cycle: null, methodId: null);
    });
    // 다음 프레임 전에 요청이 교체돼도 FutureBuilder에 전달할 오류는 보존한다.
    _displayPeriod.ignore();
  }

  /// Wallet에서 목록이 바뀌어도 현재 선택을 ID로 찾아 유지한다.
  void _refreshData() {
    _spendingYears.clear();
    final pending = _overview = _loadOverview();
    pending.then((overview) {
      if (!mounted || !identical(pending, _overview) || _method == null) return;
      final index = overview.methods.indexWhere((entry) => entry.id == _method?.id);
      final method = index < 0 ? null : overview.methods[index];
      setState(() {
        _method = method;
        if (method == null) _anchor = _currentMonth;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !identical(pending, _overview) ||
            _method?.id != method?.id || !_carousel.hasClients) {
          return;
        }
        if (_carousel.page?.round() != index + 1) _carousel.jumpToPage(index + 1);
      });
    }, onError: (Object _, StackTrace _) {});
    _income = _loadIncome();
    _loadSelectedPeriod();
  }

  /// 캐러셀에서 새 결제수단을 고르면 해당 결제수단의 현재 기간으로 이동한다.
  void _selectMethod(PaymentMethod? method) {
    if (method?.id == _method?.id) return;
    setState(() {
      _method = method;
      _anchor = method?.type == 'credit' ? _today : _currentMonth;
      _loadSelectedPeriod();
    });
  }

  /// 첫 조회 또는 결제수단 조회 실패 후 현재 선택을 다시 불러온다.
  void _reload() => setState(_refreshData);

  /// 현재 결제수단을 유지한 채 월이나 서버가 준 사이클 기준일로 이동한다.
  void _selectAnchor(DateTime anchor) {
    if (anchor == _anchor || anchor.year < 2 || anchor.year > 9997) return;
    setState(() {
      _anchor = anchor;
      _loadSelectedPeriod();
    });
  }

  /// 월 선택 시트를 닫기 전에 선택한 결제수단이 바뀌었는지 확인한다.
  Future<void> _pickMonth() async {
    final methodId = _method?.id;
    final selected = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => HomeMonthSheet(
        initialMonth: _monthOf(_anchor),
        maxHeight: MediaQuery.sizeOf(context).height * .75,
      ),
    );
    if (mounted && selected != null && methodId == _method?.id) {
      _selectAnchor(_monthOf(selected));
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: _lightStatusBar ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: AppTokens.background,
      body: AnimatedContainer(
        key: const Key('dashboard-status-background'),
        duration: dashboardDuration(context, const Duration(milliseconds: 200)),
        color: _lightStatusBar ? AppTokens.background : AppTokens.brandPurple,
        child: SafeArea(
          bottom: false,
          child: ColoredBox(
            color: _overscrollingTop ? AppTokens.brandPurple : AppTokens.background,
            child: FutureBuilder<_DashboardPeriodData>(
              future: _displayPeriod,
              builder: _dashboardScroll,
            ),
          ),
        ),
      ),
      bottomNavigationBar: MainTabNavigation(
        selectedIndex: 1,
        isMember: widget.isMember,
        onSelected: (index) => MainTabScope.maybeOf(context)?.select(index),
      ),
    ),
  );

  /// 최초에는 카드 모양만 그리고 재조회 중에는 기존 콘텐츠를 같은 위치에 유지한다.
  Widget _dashboardScroll(BuildContext context, AsyncSnapshot<_DashboardPeriodData> periodSnapshot) {
    final previousData = periodSnapshot.data;
    final data = previousData != null && previousData.methodId == _method?.id ? previousData : null;
    final loading = periodSnapshot.connectionState != ConnectionState.done;
    final initialLoading = loading && data == null;
    final isAll = _method == null;
    final cycle = data?.cycle;
    final cycleWindow = cycle?.window;
    final isCycle = _method?.type == 'credit';
    final month = _monthOf(_anchor);
    final periodLabel = !isCycle ? '${homeMonths[month.month - 1]} ${month.year}'
        : cycleWindow == null ? 'Statement cycle'
        : 'Cycle ${formatDashboardShortDate(cycleWindow.start)} – '
            '${formatDashboardShortDate(cycleWindow.endInclusive)}';
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverToBoxAdapter(
          child: Material(
            key: _headerKey,
            color: AppTokens.brandPurple,
            child: FutureBuilder<_DashboardOverview>(
              future: _overview,
              builder: (context, snapshot) {
                final overview = snapshot.data;
                final loadingHeader = snapshot.connectionState != ConnectionState.done;
                if (!loadingHeader && overview == null) {
                  return Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      children: [
                        Text(
                          'Couldn’t load the dashboard.',
                          style: AppTypography.bodyMedium.copyWith(color: AppTokens.textInverse),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppButton(label: 'Try again', onPressed: _reload),
                      ],
                    ),
                  );
                }
                return DashboardHeader(
                  summary: overview?.summary,
                  methods: overview?.methods ?? const [],
                  today: _today,
                  controller: _carousel,
                  selectedMethodId: _method?.id,
                  onSelected: _selectMethod,
                );
              },
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: ColoredBox(
            color: AppTokens.brandPurple,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: AppTokens.background,
                borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xl, AppSpacing.xl, AppSpacing.threeXL),
                child: Column(
                  spacing: AppSpacing.md,
                  children: [
                    DashboardPeriodSwitch(
                      label: periodLabel,
                      isCycle: isCycle,
                      onPickMonth: isCycle ? null : _pickMonth,
                      onPrevious: isCycle
                          ? (loading || cycle == null ? null : () => _selectAnchor(cycle.previousAnchor))
                          : () => _selectAnchor(DateTime.utc(month.year, month.month - 1)),
                      onNext: isCycle
                          ? (loading || cycle == null ? null : () => _selectAnchor(cycle.nextAnchor))
                          : () => _selectAnchor(DateTime.utc(month.year, month.month + 1)),
                    ),
                    if (initialLoading)
                      DashboardAnalyticsSkeleton(showByCard: isAll)
                    else if (data == null)
                      Column(
                        children: [
                          Text(
                            'Couldn’t load this period.',
                            style: AppTypography.bodyMedium,
                          ),
                          TextButton(onPressed: _reload, child: const Text('Try again')),
                        ],
                      )
                    else
                      _withLoadingOpacity(
                        context,
                        loading: loading,
                        child: DashboardAnalytics(
                          key: ValueKey(data.methodId),
                          showAll: isAll,
                          isCycle: isCycle,
                          month: _monthOf(data.anchor),
                          today: _today,
                          onSelectMonth: (date) => _selectAnchor(_monthOf(date)),
                          loadSpendingYear: _loadSpendingYear,
                          summary: data.summary,
                          receivedIncome: _income,
                          onRetryCashFlow: () => setState(() {
                            _income = _loadIncome();
                          }),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SliverFillRemaining(
          hasScrollBody: false,
          child: ColoredBox(color: AppTokens.background),
        ),
      ],
    );
  }

  /// 스크롤과 기간 선택은 계속 허용하고 이전 데이터의 조작만 잠시 막는다.
  Widget _withLoadingOpacity(BuildContext context, {required bool loading, required Widget child}) => AnimatedOpacity(
    opacity: loading ? .65 : 1,
    duration: dashboardDuration(context, dashboardCashFlowDuration),
    curve: dashboardEaseInOut,
    child: IgnorePointer(ignoring: loading, child: child),
  );

}
