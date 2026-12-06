import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../calendar/calendar_dates.dart';
import '../data/payment_methods/payment_method_repository.dart';
import '../design_system/closing_day_picker.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../home/home_format.dart';
import '../home/widgets/home_month_sheet.dart';
import '../navigation/expense_changes.dart';
import '../navigation/main_tab_navigation.dart';
import '../navigation/main_tab_switch.dart';
import '../navigation/guest_save_prompt.dart';
import '../navigation/main_tab_shell.dart';
import '../navigation/wallet_changes.dart';
import '../navigation/income_changes.dart';
import '../onboarding/onboarding_card_color.dart';
import '../onboarding/widgets/onboarding_custom_card_sheet.dart';
import 'dashboard_analytics.dart';
import 'dashboard_motion.dart';
import 'dashboard_period_switch.dart';
import 'dashboard_models.dart';
import 'dashboard_repository.dart';
import 'dashboard_statement_card.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.isMember,
    required this.onHome,
    required this.onProfile,
    this.referenceDate,
    this.onWallet,
  });

  final bool isMember;
  final VoidCallback onHome;
  final VoidCallback onProfile;
  final VoidCallback? onWallet;
  final DateTime? referenceDate;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final _carousel = PageController(viewportFraction: .895);
  final _scroll = ScrollController();
  final _headerKey = GlobalKey();
  bool _lightStatusBar = false;
  bool _overscrollingTop = false;
  late Future<DashboardSummary> _summary;
  Future<DashboardSummary>? _period;
  Future<DashboardSummary>? _rollingPeriod;
  bool _showRolling = false;
  bool _rollingToggle = false;
  late Future<Map<DateTime, int>?> _income;
  late Future<List<DashboardCashMonth>?> _cashFlow;
  late DateTime _month;
  DateTime get _today => calendarDate(widget.referenceDate ?? DateTime.now());
  DateTime get _currentMonth => DateTime.utc(_today.year, _today.month);
  var _cardIndex = 0;
  var _addingCard = false;
  var _walletChanged = false;

  @override
  void initState() {
    super.initState();
    walletRevision.addListener(_sharedDataDidChange);
    incomeRevision.addListener(_sharedDataDidChange);
    expenseRevision.addListener(_sharedDataDidChange);
    _month = _currentMonth;
    _scroll.addListener(_updateStatusBar);
    _refreshData();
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

  /// 다른 탭의 카드와 수입 변경을 대시보드 집계에도 반영한다.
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

  Future<DashboardSummary> _load(DateTime month) {
    if (!widget.isMember) {
      return SynchronousFuture(const DashboardSummary.empty());
    }
    final repository = DashboardRepository.instance;
    if (repository == null) {
      return Future.error(StateError('Dashboard API is not configured'));
    }
    return repository.load(_today, month: month);
  }

  Future<DashboardSummary> _loadRolling() async {
    if (!widget.isMember) {
      return const DashboardSummary.empty();
    }
    final repository = DashboardRepository.instance;
    if (repository == null) throw StateError('Dashboard API is not configured');
    return repository.loadPast30Days(_today);
  }

  void _togglePeriod() {
    setState(() {
      _rollingToggle = !_rollingToggle;
    });
  }

  void _applyPeriod() {
    if (_showRolling == _rollingToggle) return;
    setState(() {
      _showRolling = _rollingToggle;
      _refreshCashFlow();
    });
  }

  Future<Map<DateTime, int>?> _loadIncome() async {
    if (!widget.isMember) return const {};
    try {
      return await DashboardRepository.instance?.loadReceivedIncome(_today);
    } catch (_) {
      return null;
    }
  }

  Future<List<DashboardCashMonth>?> _loadCashFlow(
    DateTime month,
    Future<DashboardSummary> period,
    Future<Map<DateTime, int>?> receivedIncome,
  ) async {
    try {
      final summary = await period;
      final income = await receivedIncome;
      if (income == null) return null;
      final first = DateTime.utc(month.year, month.month - 5);
      final previous = first.year < month.year ? await _load(first) : null;
      final spending = {
        for (final bucket in previous?.yearly ?? const <DashboardBucket>[])
          bucket.date: bucket.cents,
        for (final bucket in summary.yearly) bucket.date: bucket.cents,
      };
      return [
            for (var offset = 0; offset < 6; offset++)
              DateTime.utc(first.year, first.month + offset),
          ]
          .map(
            (date) => (
              date: date,
              income: income[date] ?? 0,
              spending: spending[date] ?? 0,
            ),
          )
          .toList();
    } catch (_) {
      return null;
    }
  }

  void _refreshCashFlow() {
    final month = _showRolling ? _currentMonth : _month;
    final period = _showRolling
        ? (_rollingPeriod ??= _loadRolling())
        : (_period ??= month == _currentMonth ? _summary : _load(month));
    _cashFlow = _loadCashFlow(month, period, _income);
  }

  void _refreshData() {
    _summary = _load(_currentMonth);
    _period = null;
    _rollingPeriod = null;
    _income = _loadIncome();
    _refreshCashFlow();
  }

  void _reload() {
    if (_carousel.hasClients) _carousel.jumpToPage(0);
    setState(() {
      _cardIndex = 0;
      _refreshData();
    });
  }

  void _selectMonth(DateTime date) {
    final month = DateTime.utc(date.year, date.month);
    if (month == _month || month.year < 2 || month.year > 9997) return;
    setState(() {
      _month = month;
      _period = null;
      _refreshCashFlow();
    });
  }

  Future<void> _pickMonth() async {
    final selected = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => HomeMonthSheet(
        initialMonth: _month,
        maxHeight: MediaQuery.sizeOf(context).height * .75,
      ),
    );
    if (mounted && selected != null) _selectMonth(selected);
  }

  Future<void> _addCard() async {
    if (!widget.isMember) {
      await showGuestSavePrompt(context);
      return;
    }

    final name = await pushDashboardDetail<String>(
      context,
      title: 'Add a card',
      builder: (_) => const OnboardingCustomCardSheet(),
    );
    if (name == null || !mounted) return;

    int? selectedDay;
    final day = await pushDashboardDetail<int>(
      context,
      title: 'Statement closing day',
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.lg),
                AppClosingDayPicker(
                  selectedDay: selectedDay,
                  onSelected: (day) => setSheetState(() => selectedDay = day),
                  today: DateTime.now(),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: 'Save card',
                  onPressed: selectedDay == null
                      ? null
                      : () => Navigator.of(context).pop(selectedDay),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (day == null || !mounted) return;

    setState(() => _addingCard = true);
    try {
      await PaymentMethodRepository.instance.createCreditCard(
        name: name,
        closingDay: day,
        color: onboardingCardColor(name),
      );
      _walletChanged = true;
      notifyWalletChanged();
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to save card. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _addingCard = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: MainTabScope.maybeOf(context) != null,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (Navigator.of(context).canPop()) { Navigator.of(context).pop(_walletChanged); } else { widget.onHome(); }
    },
    child: AnnotatedRegion<SystemUiOverlayStyle>(
    value: _lightStatusBar ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: AppTokens.background,
      body: AnimatedContainer(
        key: const Key('dashboard-status-background'),
        duration: dashboardDuration(context, const Duration(milliseconds: 200)),
        color: _lightStatusBar ? AppTokens.background : AppTokens.brandPurple,
        child: SafeArea(
        bottom: false,
        child: ColoredBox(color: _overscrollingTop ? AppTokens.brandPurple : AppTokens.background, child: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(
              child: Material(
                  key: _headerKey,
                  color: AppTokens.brandPurple,
                  child: FutureBuilder<DashboardSummary>(
                    future: _summary,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Padding(
                          padding: EdgeInsets.all(AppSpacing.fiveXL),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: AppTokens.textInverse,
                            ),
                          ),
                        );
                      }
                      if (snapshot.hasError || !snapshot.hasData) {
                        return Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            children: [
                              Text(
                                'Couldn’t load the dashboard.',
                                style: AppTypography.bodyMedium.copyWith(
                                  color: AppTokens.textInverse,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              AppButton(label: 'Try again', onPressed: _reload),
                            ],
                          ),
                        );
                      }
                      return _header(context, snapshot.data!);
                    },
                  ),
              ),
            ),
            SliverToBoxAdapter(
              child: ColoredBox(color: AppTokens.brandPurple, child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: AppTokens.background,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(AppRadius.xl),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.xl,
                    AppSpacing.xl,
                    AppSpacing.threeXL,
                  ),
                  child: Column(
                    spacing: AppSpacing.md,
                    children: [
                      DashboardPeriodSwitch(
                        rolling: _rollingToggle,
                        today: _today,
                        month: _month,
                        onToggle: _togglePeriod,
                        onSettled: _applyPeriod,
                        onPickMonth: _pickMonth,
                        onPreviousMonth: () => _selectMonth(
                          DateTime.utc(_month.year, _month.month - 1),
                        ),
                        onNextMonth: () => _selectMonth(
                          DateTime.utc(_month.year, _month.month + 1),
                        ),
                      ),
                      FutureBuilder<DashboardSummary>(
                        future: _showRolling ? _rollingPeriod : _period,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState !=
                              ConnectionState.done) {
                            return const Padding(
                              padding: EdgeInsets.all(AppSpacing.xl),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          final data = snapshot.data;
                          if (data == null) {
                            return Column(
                              children: [
                                Text(
                                  _showRolling
                                      ? 'Couldn’t load the past 30 days.'
                                      : 'Couldn’t load this month.',
                                  style: AppTypography.bodyMedium,
                                ),
                                TextButton(
                                  onPressed: _reload,
                                  child: const Text('Try again'),
                                ),
                              ],
                            );
                          }
                          return DashboardAnalytics(
                            key: ValueKey((_month, _showRolling)),
                            rolling: _showRolling,
                            summary: data,
                            cashFlow: _cashFlow,
                            onRetryCashFlow: () => setState(() {
                              _income = _loadIncome();
                              _refreshCashFlow();
                            }),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              )),
            ),
            const SliverFillRemaining(
              hasScrollBody: false,
              child: ColoredBox(color: AppTokens.background),
            ),
          ],
        )),
      )),
      bottomNavigationBar: MainTabNavigation(
        selectedIndex: 1,
        isMember: widget.isMember,
        onSelected: (index) {
          final shell = MainTabScope.maybeOf(context);
          if (shell != null) { shell.select(index); return; }
          if (index == 0) { if (Navigator.of(context).canPop()) { Navigator.of(context).pop(_walletChanged); } else { widget.onHome(); } }
          if (index == 3) { if (_walletChanged && Navigator.of(context).canPop()) { Navigator.of(context).pop(const MainTabSwitch(3, walletChanged: true)); } else { widget.onWallet?.call(); } }
          if (index == 4) { if (_walletChanged && Navigator.of(context).canPop()) { Navigator.of(context).pop(const MainTabSwitch(4, walletChanged: true)); } else { widget.onProfile(); } }
        },
      ),
    )),
  );

  Widget _header(BuildContext context, DashboardSummary summary) {
    final statements = summary.statements;
    final itemCount = statements.length + (widget.isMember ? 1 : 0);
    final scaled = MediaQuery.textScalerOf(context).scale(28);
    final cardHeight = 208.0 + (scaled - 28).clamp(0.0, double.infinity) * 5;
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
                    _showRolling ? 'Past 30 days' : 'Spent this month',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppTokens.textInverse.withValues(alpha: .7),
                    ),
                  ),
                ),
                Text(
                  formatHomeMoney(
                    _showRolling
                        ? summary.rollingSpendingCents
                        : summary.monthlySpendingCents,
                  ),
                  style: AppTypography.displayAmount.copyWith(
                    color: AppTokens.textInverse,
                    fontSize: 20,
                    letterSpacing: -.4,
                  ),
                ),
              ],
            ),
          ),
          if (itemCount > 0) ...[
            const SizedBox(height: AppSpacing.lg),
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.xl),
              child: SizedBox(
                height: cardHeight,
                child: PageView.builder(
                  key: const Key('dashboard-statement-carousel'),
                  controller: _carousel,
                  padEnds: false,
                  itemCount: itemCount,
                  onPageChanged: (index) => setState(() => _cardIndex = index),
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.md),
                    child: index < statements.length
                        ? DashboardStatementCard(
                            statement: statements[index],
                            onTap: () => showComingSoonToast(context),
                          )
                        : _AddCardTile(onTap: _addingCard ? null : _addCard),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            AppPageIndicator(
              count: itemCount,
              activeIndex: _cardIndex.clamp(0, itemCount - 1).toInt(),
              color: AppTokens.textPrimary,
              inactiveColor: AppTokens.borderSubtle,
            ),
          ],
        ],
      ),
    );
  }
}

class _AddCardTile extends StatelessWidget {
  const _AddCardTile({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppTokens.surface,
    shape: const RoundedRectangleBorder(
      side: BorderSide(width: 1.5, color: AppTokens.borderSubtle),
      borderRadius: BorderRadius.all(Radius.circular(AppSpacing.twoXL)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: AppSpacing.fiveXL,
            height: AppSpacing.fiveXL,
            decoration: const BoxDecoration(
              color: AppTokens.brandLime,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: SvgPicture.asset('assets/dashboard/add_card.svg'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Add a card', style: AppTypography.bodyMediumStrong),
          Text(
            'Credit card',
            style: AppTypography.caption.copyWith(
              color: AppTokens.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}
