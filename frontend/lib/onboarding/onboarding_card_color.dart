// KO: 온보딩에서 새 카드의 카드사별 기본 색상을 디자인 토큰으로 정해 저장용 HEX 값으로 변환한다. | EN: Selects new card colors from design tokens by issuer and returns the hex value for saving.

import '../design_system/tokens.dart';

/// 온보딩 카드사의 기본 색상을 공통 색상 토큰에서 선택한다.
String onboardingCardColor(String name) {
  final color = switch (name) {
    'Chase' => AppCardBrandColors.chase,
    'Amex' => AppCardBrandColors.amex,
    'Capital One' => AppCardBrandColors.capitalOne,
    'Citi' => AppCardBrandColors.citi,
    'Discover' => AppCardBrandColors.discover,
    'Apple Card' => AppPalette.neutral100,
    'Bank of America' => AppCardBrandColors.bankOfAmerica,
    'Wells Fargo' => AppCardBrandColors.wellsFargo,
    'Mastercard' => AppCardBrandColors.mastercard,
    'US Bank' => AppCardBrandColors.usBank,
    _ => AppPalette.neutral200,
  };
  return '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
