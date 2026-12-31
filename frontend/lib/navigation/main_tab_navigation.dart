// KO: 하단 탭 선택을 화면 전환으로 전달하고 가운데 추가 버튼에서 공통 거래 등록 흐름을 연다. | EN: Connects bottom navigation taps to tab routing and opens the shared transaction add flow from the center button.

import 'package:flutter/material.dart';

import '../design_system/bottom_navigation.dart';
import '../home/transaction_add_flow.dart';

/// 각 탭의 하단 바에 같은 지출·수입 추가 동작을 연결한다.
class MainTabNavigation extends StatefulWidget {
  const MainTabNavigation({
    super.key,
    required this.selectedIndex,
    required this.isMember,
    required this.onSelected,
    this.beforeAdd,
    this.entryData,
  });

  final int selectedIndex;
  final bool isMember;
  final ValueChanged<int> onSelected;
  final Future<void> Function()? beforeAdd;
  final TransactionEntryData? entryData;

  /// 각 탭에서 추가 화면의 중복 진입 여부를 유지한다.
  @override
  State<MainTabNavigation> createState() => _MainTabNavigationState();
}

class _MainTabNavigationState extends State<MainTabNavigation> {
  bool _opening = false;

  /// 입력에 필요한 데이터를 기다리는 동안 같은 탭의 중복 진입을 막는다.
  Future<void> _openAdd() async {
    if (_opening) return;
    _opening = true;
    try {
      await widget.beforeAdd?.call();
      if (!mounted) return;
      await showTransactionAddFlow(
        context,
        isMember: widget.isMember,
        entryData: widget.entryData,
      );
    } finally {
      _opening = false;
    }
  }

  /// 디자인 시스템의 하단 바에 현재 탭과 공통 동작을 전달한다.
  @override
  Widget build(BuildContext context) => AppBottomNavigation(
    selectedIndex: widget.selectedIndex,
    onSelected: widget.onSelected,
    onAdd: _openAdd,
  );
}
