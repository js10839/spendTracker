// KO: 하단 탭 아이콘·라벨, 선택 상태, 가운데 추가 버튼을 렌더링하는 공용 내비게이션 바다. | EN: Renders shared bottom navigation, including tab icons, labels, selection, and the center add button.

import 'package:flutter/material.dart';

import 'app_icon.dart';
import 'tokens.dart';
import 'typography.dart';

/// 주요 화면에서 공유할 하단 탐색 표시를 담당한다.
class AppBottomNavigation extends StatelessWidget {
  const AppBottomNavigation({
    super.key,
    required this.selectedIndex,
    this.onSelected,
    this.onAdd,
  });

  final int selectedIndex;
  final ValueChanged<int>? onSelected;
  final VoidCallback? onAdd;

  @override
  /// 가운데 추가 버튼과 네 개의 화면 탭을 같은 간격으로 배치한다.
  Widget build(BuildContext context) => ColoredBox(
    color: AppTokens.background,
    child: SafeArea(
      top: false,
      child: Container(
        height: 66,
        decoration: const BoxDecoration(
          color: AppTokens.background,
          border: Border(top: BorderSide(color: AppTokens.borderSubtle)),
        ),
        child: Row(
          children: [
            _tab(0, 'Home', AppIconData.home4),
            _tab(1, 'Dashboard', AppIconData.signalFull),
            Expanded(
              child: Center(
                child: SizedBox(
                  width: 54,
                  height: 54,
                  child: Material(
                    color: AppTokens.brandLime,
                    shape: const CircleBorder(),
                    child: InkWell(
                      key: const Key('bottom-navigation-add'),
                      customBorder: const CircleBorder(),
                      onTap: onAdd,
                      child: const Center(
                        child: AppIcon.bottomBarAdd(
                          semanticLabel: 'Add to today',
                          color: AppTokens.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _tab(3, 'Wallet', AppIconData.wallet),
            _tab(4, 'Profile', AppIconData.user),
          ],
        ),
      ),
    ),
  );

  /// 선택된 탭의 색을 강조하고 화면 이동은 호출자에게 맡긴다.
  Widget _tab(int index, String label, AppIconData icon) => Expanded(
    child: InkWell(
      onTap: onSelected == null ? null : () => onSelected!(index),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppIcon(
            icon,
            color: index == selectedIndex
                ? AppTokens.brandPurple
                : AppTokens.textSecondary,
          ),
          // 아이콘 프레임이 2px 커져도 아이콘과 라벨을 합친 높이는 유지한다.
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            style: AppTypography.caption.copyWith(
              fontSize: 10,
              color: index == selectedIndex
                  ? AppTokens.brandPurple
                  : AppTokens.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}
