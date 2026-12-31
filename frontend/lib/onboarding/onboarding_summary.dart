// KO: 선택한 카드별 마감일과 수입 주기를 온보딩 단계 사이에 전달하는 데이터 타입이다. | EN: Carries selected card closing days and income frequency between onboarding steps.

/// 온보딩에서 선택한 카드와 수입 주기를 다음 화면에 전달한다.
class OnboardingSummary {
  const OnboardingSummary({this.cards = const {}, this.income});

  final Map<String, int> cards;
  final String? income;
}
