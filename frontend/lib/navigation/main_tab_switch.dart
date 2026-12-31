// KO: 기존 화면을 닫으면서 이동할 탭과 지갑 변경 여부를 이전 화면에 전달하는 결과 타입이다. | EN: Carries the target tab and wallet change status back when an existing route is popped.

/// 홈 위에 열린 탭을 닫고 다른 탭으로 이동할 때 전달하는 결과다.
class MainTabSwitch {
  const MainTabSwitch(this.index, {this.walletChanged = false});
  final int index;
  final bool walletChanged;
}
