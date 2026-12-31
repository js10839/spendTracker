// KO: 홈 상단의 합계·Simple/Detail 전환과 결제수단 필터, 기간 선택, 검색 컨트롤을 표시한다. | EN: Renders Home totals, the Simple/Detail switch, and the payment filter, period picker, and search controls.

import 'package:flutter/material.dart';

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import '../home_format.dart';

/// 헤더에서 순서대로 보여 줄 금액 종류다.
enum HomeTotalMode { spending, net, income }

/// 홈의 금액과 필터, 월 선택 및 검색 컨트롤을 표시한다.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.amount,
    required this.income,
    required this.totalMode,
    required this.onTotalTap,
    required this.view,
    required this.month,
    required this.showSearch,
    required this.search,
    required this.filterLink,
    required this.monthLink,
    required this.filterAnchorKey,
    required this.monthAnchorKey,
    required this.monthControlWidth,
    required this.onViewChanged,
    required this.onOpenFilter,
    required this.onOpenMonthPicker,
    required this.onMoveMonth,
    required this.onOpenSearch,
    required this.onCancelSearch,
    required this.onSearchChanged,
    this.liveFilterName,
    this.liveRangeLabel,
    this.liveSpendingLabel,
    this.hideTotals = false,
    this.showTotalsSkeleton = false,
    this.searchEnabled = true,
    this.totalsEnabled = true,
    this.onLightBackground,
  });
  final int amount, income, view;
  final HomeTotalMode totalMode;
  final VoidCallback onTotalTap;
  final DateTime month;
  final bool showSearch;
  final TextEditingController search;
  final LayerLink filterLink, monthLink;
  final GlobalKey filterAnchorKey, monthAnchorKey;
  final double monthControlWidth;
  final ValueChanged<int> onViewChanged;
  final ValueChanged<int>? onMoveMonth;
  final VoidCallback? onOpenFilter, onOpenMonthPicker;
  final VoidCallback onOpenSearch, onCancelSearch;
  final ValueChanged<String> onSearchChanged;
  final String? liveFilterName, liveRangeLabel, liveSpendingLabel;
  final bool hideTotals;
  final bool showTotalsSkeleton;
  final bool searchEnabled;
  final bool totalsEnabled;
  final bool? onLightBackground;

  /// 수입 화면에서 밝은 배경에 맞는 컨트롤을 사용한다.
  bool get _lightHeader => onLightBackground ?? totalMode == HomeTotalMode.income;
  /// 배경에 맞춰 헤더 텍스트의 기본 색을 정한다.
  Color get _controlColor => _lightHeader ? AppTokens.textPrimary : AppTokens.textInverse;

  /// Figma의 금액, 보기 전환, 필터 및 월 선택 도구를 헤더에 배치한다.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.xl,
      AppSpacing.xs,
      AppSpacing.xl,
      18,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: Text(
                      switch (totalMode) {
                        HomeTotalMode.spending => liveSpendingLabel ?? 'Spent this month',
                        HomeTotalMode.net => 'Total Spending + Income',
                        HomeTotalMode.income => 'Total Income',
                      },
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMedium.copyWith(
                        color: _controlColor.withValues(alpha: 0.70),
                      ),
                        )),
                        const SizedBox(width: AppSpacing.sm),
                        AppPageIndicator(count: HomeTotalMode.values.length, activeIndex: totalMode.index, color: _controlColor),
                      ],
                    ),
                  ),
                  AppSegmentedControl(
                    selectedIndex: view,
                    animateSelection: true,
                    tone: _lightHeader ? AppSegmentedControlTone.onLightColor : AppSegmentedControlTone.onColor,
                    onChanged: onViewChanged,
                  ),
                ],
              ),
              if (showTotalsSkeleton)
                _totalPlaceholder()
              else
                Semantics(
                  button: totalsEnabled,
                  child: GestureDetector(
                    key: const Key('home-total-amount'),
                    onTap: totalsEnabled ? onTotalTap : null,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        hideTotals ? '—' : formatHomeMoney(switch (totalMode) {
                          HomeTotalMode.spending => amount,
                          HomeTotalMode.net => income - amount,
                          HomeTotalMode.income => income,
                        }),
                        style: AppTypography.displayAmount.copyWith(color: _controlColor),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, constraints) => Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: _filterMaxWidth(context, constraints.maxWidth)),
              child: _filterButton(),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(showSearch),
                tween: Tween(begin: 0, end: 1),
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                builder: (context, opacity, child) => Opacity(opacity: opacity, child: child),
                child: showSearch ? _searchField(context) : _monthSwitcher(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            if (showSearch)
              TextButton(
                onPressed: onCancelSearch,
                style: TextButton.styleFrom(
                  foregroundColor: _controlColor,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(52, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Cancel',
                  style: AppTypography.bodyLarge.copyWith(
                    color: _controlColor,
                  ),
                ),
              )
            else
              Opacity(opacity: searchEnabled ? 1 : .5, child: IgnorePointer(ignoring: !searchEnabled, child: _searchButton())),
          ],
        )),
      ],
    ),
  );

  /// 정상 금액의 행 높이를 유지하면서 레퍼런스의 총액 자리 표시자를 그린다.
  Widget _totalPlaceholder() => ExcludeSemantics(
    child: SizedBox(
      key: const Key('home-total-skeleton'),
      width: 184,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Text(' ', style: AppTypography.displayAmount),
          Positioned.fill(
            child: Center(
              child: Container(
                width: double.infinity,
                height: 44,
                decoration: BoxDecoration(
                  color: _controlColor.withValues(alpha: .3),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  /// 기간 글자와 양쪽 화살표의 공간을 확보한 뒤 필터 폭을 제한한다.
  double _filterMaxWidth(BuildContext context, double width) {
    final label = TextPainter(text: TextSpan(text: _monthLabel, style: AppTypography.bodyLarge), textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context))..layout();
    final reserved = showSearch ? 110.0 : label.width + 56 + 4;
    final trailing = showSearch ? 52.0 : 40.0;
    return (width - reserved - trailing - 2 * AppSpacing.sm).clamp(46.0, width);
  }

  /// 필터 버튼의 위치를 시트가 열린 동안 강조 표시와 연결한다.
  Widget _filterButton() => CompositedTransformTarget(
    key: filterAnchorKey,
    link: filterLink,
    child: filterPill(key: const Key('home-card-filter'), onTap: onOpenFilter),
  );

  /// 헤더와 강조 표시가 같은 40픽셀 필터 캡슐을 그린다.
  Widget filterPill({Key? key, VoidCallback? onTap}) => Material(
    key: key,
    color: _lightHeader ? AppTokens.brandPurple : AppTokens.brandLime,
    shape: const StadiumBorder(),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: SizedBox(
        height: 40,
        child: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.md, right: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: Text(
                liveFilterName ?? 'All',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyLarge.copyWith(color: _lightHeader ? AppTokens.textInverse : AppTokens.textPrimary),
              )),
              const SizedBox(width: 6),
              SizedBox.square(
                dimension: 18,
                child: Center(
                  child: AppIcon(
                    AppIconData.sliderHorizontal,
                    size: 16,
                    color: _lightHeader ? AppTokens.textInverse : AppTokens.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// 월 선택 캡슐의 위치를 시트의 강조 표시와 연결한다.
  Widget _monthSwitcher() => CompositedTransformTarget(
    key: monthAnchorKey,
    link: monthLink,
    child: _monthPill(key: const Key('home-month-switcher')),
  );

  /// 월 캡슐의 위치와 크기는 유지하고 시트가 열리면 색만 바꾼다.
  Widget _monthPill({Key? key, bool active = false}) => Container(
    key: key,
    height: 40,
    decoration: BoxDecoration(
      color: active
          ? AppTokens.background
          : AppTokens.background.withValues(alpha: _lightHeader ? 0.35 : 0.18),
      border: Border.all(color: _lightHeader ? AppTokens.textPrimary : AppTokens.textInverse, width: _lightHeader ? 1 : 1.2),
      borderRadius: BorderRadius.circular(AppRadius.full),
      boxShadow: [AppShadows.headerControl],
    ),
    child: Row(
      children: [
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28),
          style: IconButton.styleFrom(minimumSize: const Size(28, 40), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          icon: AppIcon(
            AppIconData.chevronLeft,
            size: 16,
            color: active ? AppTokens.textPrimary : _controlColor,
          ),
          onPressed: onMoveMonth == null ? null : () => onMoveMonth!(-1),
        ),
        Expanded(
          child: InkWell(
            onTap: onOpenMonthPicker,
            child: Center(
              child: Text(
                _monthLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyLarge.copyWith(
                  color: active ? AppTokens.textPrimary : _controlColor,
                ),
              ),
            ),
          ),
        ),
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28),
          style: IconButton.styleFrom(minimumSize: const Size(28, 40), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          icon: AppIcon(
            AppIconData.chevronRight,
            size: 16,
            color: active ? AppTokens.textPrimary : _controlColor,
          ),
          onPressed: onMoveMonth == null ? null : () => onMoveMonth!(1),
        ),
      ],
    ),
  );

  /// 원본 캡슐과 같은 폭으로 선택 상태를 겹쳐 표시한다.
  Widget activeMonthSwitcher() => SizedBox(
    width: monthControlWidth,
    child: _monthPill(key: const Key('home-month-highlight'), active: true),
  );

  /// 헤더와 강조 표시에서 같은 월 문구를 사용한다.
  String get _monthLabel => liveRangeLabel ?? '${homeMonths[month.month - 1]} ${month.year}';

  /// 원형 검색 버튼은 헤더 배경에 맞는 아이콘 색을 사용한다.
  Widget _searchButton() => InkWell(
    key: const Key('home-search-button'),
    onTap: onOpenSearch,
    customBorder: const CircleBorder(),
    child: Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppTokens.background.withValues(alpha: _lightHeader ? 0.35 : 0.18),
        shape: BoxShape.circle,
        border: Border.all(color: _controlColor, width: _lightHeader ? 1 : 1.2),
        boxShadow: [AppShadows.headerControl],
      ),
      child: AppIcon(AppIconData.magnifyingGlass, size: 20, color: _controlColor),
    ),
  );

  /// 달력 위의 검색창을 카드 필터와 같은 헤더 줄에 표시한다.
  Widget _searchField(BuildContext context) => Container(
    key: const Key('home-search-field'),
    height: 40,
    padding: const EdgeInsets.only(left: 14, right: 18),
    decoration: BoxDecoration(
      color: AppTokens.background.withValues(alpha: _lightHeader ? 0.35 : 0.18),
      border: Border.all(color: _controlColor, width: _lightHeader ? 1 : 1.2),
      borderRadius: BorderRadius.circular(AppRadius.full),
    ),
    child: Row(
      children: [
        AppIcon(AppIconData.magnifyingGlass, size: 20, color: _controlColor),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: TextField(
            controller: search,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            onChanged: onSearchChanged,
            cursorColor: _controlColor,
            style: AppTypography.bodyLarge.copyWith(
              color: _controlColor,
            ),
            decoration: InputDecoration(
              hintText: 'Search',
              hintStyle: AppTypography.bodyLarge.copyWith(
                color: _controlColor.withValues(alpha: 0.70),
              ),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
      ],
    ),
  );
}
