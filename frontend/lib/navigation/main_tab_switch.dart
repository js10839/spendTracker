/// 홈 위에 열린 탭을 닫고 다른 탭으로 이동할 때 전달하는 결과다.
class MainTabSwitch {
  const MainTabSwitch(this.index, {this.walletChanged = false});
  final int index;
  final bool walletChanged;
}
