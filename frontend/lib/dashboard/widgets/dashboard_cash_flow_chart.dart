// KO: Income vs. spending 카드 안의 Net by month 차트를 그린다. 반기 스와이프와 막대의 월 선택을 처리한다. | EN: Draws the Net by month chart, handles swipes between half-year pages, and passes bar selections to the Dashboard.

part of 'dashboard_cash_flow_card.dart';

class _CashFlowChart extends StatelessWidget {
  const _CashFlowChart({
    required this.month,
    required this.today,
    required this.income,
    required this.yearly,
    required this.loadYear,
    required this.onSelectMonth,
  });

  final DateTime month;
  final DateTime today;
  final Map<DateTime, int> income;
  final List<DashboardBucket> yearly;
  final Future<List<DashboardBucket>> Function(int year, bool retry)? loadYear;
  final ValueChanged<DateTime>? onSelectMonth;

  /// 반기마다 축을 공유하고 데이터가 없는 미래 월에는 라벨만 표시한다.
  Widget _chart(List<DateTime> dates, List<DashboardBucket>? yearly) {
    final selectMonth = onSelectMonth;
    final currentMonth = DateTime.utc(today.year, today.month);
    final spending = {for (final bucket in yearly ?? const <DashboardBucket>[]) bucket.date: bucket.cents};
    final netValues = {
      for (final date in dates)
        if (!date.isAfter(currentMonth) && yearly != null) date: (income[date] ?? 0) - (spending[date] ?? 0),
    };
    final maxNet = netValues.values.fold(1, (maxNet, net) => math.max(maxNet, net.abs()));
    return Stack(
      children: [
        const Positioned(
          left: 0,
          right: 0,
          top: _CashColumn._verticalInset + _CashColumn._plotHeight / 2,
          child: ColoredBox(color: AppTokens.borderSubtle, child: SizedBox(height: 1)),
        ),
        Row(
          children: [
            for (final date in dates)
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: _CashColumn(
                    date: date,
                    net: netValues[date],
                    selected: netValues.containsKey(date) && date == month,
                    limit: maxNet,
                    onTap: netValues.containsKey(date) && selectMonth != null ? () => selectMonth(date) : null,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// 반기별 순금액 차트와 월 라벨을 표시한다.
  @override
  Widget build(BuildContext context) {
    final caption = AppTypography.caption;
    final labelHeight = MediaQuery.textScalerOf(context).scale(caption.fontSize!) * caption.height!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text('Net by month', style: dashboardCaption),
        _DashboardHalfYearPager(
          pagerKey: const Key('dashboard-cash-flow-month-pager'),
          height: _CashColumn._plotHeight + _CashColumn._verticalInset * 3 + labelHeight.ceilToDouble(),
          month: month,
          today: today,
          yearly: yearly,
          loadYear: loadYear,
          chartBuilder: _chart,
        ),
      ],
    );
  }
}

class _DashboardHalfYearPager extends StatefulWidget {
  const _DashboardHalfYearPager({required this.pagerKey, required this.height, required this.month, required this.today, required this.yearly, required this.loadYear, required this.chartBuilder});

  final Key pagerKey;
  final double height;
  final DateTime month;
  final DateTime today;
  final List<DashboardBucket> yearly;
  final Future<List<DashboardBucket>> Function(int year, bool retry)? loadYear;
  final Widget Function(List<DateTime> dates, List<DashboardBucket>? spending) chartBuilder;

  @override
  State<_DashboardHalfYearPager> createState() => _DashboardHalfYearPagerState();
}

class _DashboardHalfYearPagerState extends State<_DashboardHalfYearPager> {
  late final _controller = PageController(initialPage: _pageOf(widget.month), keepPage: false);

  /// 기존 월 선택기의 연도 하한부터 반기마다 페이지 번호를 붙인다.
  int _pageOf(DateTime date) => (date.year - 2) * 2 + (date.month - 1) ~/ 6;

  @override
  void didUpdateWidget(covariant _DashboardHalfYearPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.month == oldWidget.month) return;
    final page = _pageOf(widget.month);
    // 차트 안에서 월을 고르면 이미 같은 반기가 열려 있다.
    if (_controller.hasClients && _controller.page == page) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.hasClients && _pageOf(widget.month) == page) {
        _controller.jumpToPage(page);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.height,
    child: PageView.builder(
      key: widget.pagerKey,
      controller: _controller,
      itemCount: math.max(_pageOf(widget.today), _pageOf(widget.month)) + 1,
      itemBuilder: (context, page) {
        final year = page ~/ 2 + 2;
        final firstMonth = page.isEven ? 1 : 7;
        final dates = [for (var offset = 0; offset < 6; offset++) DateTime.utc(year, firstMonth + offset)];
        final yearly = widget.yearly;
        if (yearly.isNotEmpty && yearly.first.date.year == year) {
          return widget.chartBuilder(dates, yearly);
        }
        final load = widget.loadYear;
        if (load == null || year > widget.today.year) return widget.chartBuilder(dates, const []);
        return FutureBuilder<List<DashboardBucket>>(
          future: load(year, false),
          builder: (context, snapshot) => Stack(
            fit: StackFit.expand,
            children: [
              widget.chartBuilder(dates, snapshot.data),
              if (snapshot.hasError)
                Center(child: TextButton(onPressed: () => setState(() { load(year, true); }), child: const Text('Try again'))),
            ],
          ),
        );
      },
    ),
  );
}

class _CashColumn extends StatelessWidget {
  const _CashColumn({
    required this.date,
    required this.net,
    required this.selected,
    required this.limit,
    required this.onTap,
  });

  final DateTime date;
  final int? net;
  final bool selected;
  final int limit;
  final VoidCallback? onTap;
  static const _plotHeight = 72.0;
  static const _verticalInset = 6.0;

  @override
  Widget build(BuildContext context) {
    final net = this.net ?? 0;
    final height = net == 0 ? 0.0 : math.max(2.0, 34 * net.abs() / limit);
    final name = homeMonths[date.month - 1];
    return Semantics(
      button: onTap != null,
      onTap: onTap,
      selected: selected,
      label: this.net == null ? '$name ${date.year}' : '$name ${date.year}, net ${_signedMoney(net)}',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: dashboardDuration(context, dashboardCashFlowDuration),
        curve: dashboardEaseInOut,
        decoration: BoxDecoration(
          // 같은 색의 알파만 바꿔 선택 전환 중 어두운 색이 섞이지 않게 한다.
          color: AppTokens.surface.withValues(alpha: selected ? 1 : 0),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 36,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: _verticalInset),
                child: Column(
                  spacing: _verticalInset,
                  children: [
                    SizedBox(
                      height: _plotHeight,
                      width: 16,
                      child: Stack(
                        children: [
                          if (height > 0)
                            Positioned(
                              left: 0,
                              right: 0,
                              top: _plotHeight / 2 - (net > 0 ? height : 0),
                              height: height,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: net < 0
                                      ? AppTokens.statusDanger
                                      : AppTokens.brandLime,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    AnimatedDefaultTextStyle(
                      duration: dashboardDuration(
                        context,
                        dashboardCashFlowDuration,
                      ),
                      curve: dashboardEaseInOut,
                      style: selected ? AppTypography.caption : dashboardCaption,
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
