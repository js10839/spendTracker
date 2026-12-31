// KO: 카테고리 이름을 공용 카테고리 타입과 아이콘으로 연결해 거래 품목에 표시한다. | EN: Maps category labels to shared category types and icons for transaction items.

import 'package:flutter/material.dart';

import 'app_icon.dart';
import 'tokens.dart';

/// 선택 화면과 거래 목록이 공유하는 카테고리 표시 이름과 아이콘이다.
enum ItemCategory {
  grocery('Grocery', AppIconData.shoppingCart1),
  dining('Dining', AppIconData.forkSpoon),
  living('Living', AppIconData.home3),
  electronics('Electronics', AppIconData.laptopCharging),
  fashion('Fashion', AppIconData.shoppingBagHandBag2),
  transport('Transport', AppIconData.schoolBusSide),
  subscription('Subscription', AppIconData.subscriptionCashflow),
  bills('Utilities·Bills', AppIconData.bill4),
  health('Health', AppIconData.healthCare2),
  entertainment('Entertainment', AppIconData.filmSlate),
  travel('Travel', AppIconData.earthAirplane),
  education('Education', AppIconData.graduationCap),
  coffee('Coffee', AppIconData.coffeeTakeawayCup),
  gifts('Gifts', AppIconData.gift),
  pets('Pets', AppIconData.petPaw),
  kids('Kids', AppIconData.balloon),
  beauty('Beauty', AppIconData.paintbrush2),
  hobbies('Hobbies', AppIconData.paintPalette),
  drinks('Drinks', AppIconData.beerPitch),
  smoking('Smoking', AppIconData.smokingArea),
  refund('Refund', AppIconData.return2),
  etc('Etc', AppIconData.horizontalMenuCircle);

  const ItemCategory(this.label, this.icon);
  final String label;
  final AppIconData icon;

  /// 기존 카테고리 이름과 서버 표시 이름을 같은 아이콘에 연결한다.
  static ItemCategory? fromLabel(String? label) {
    if (label == 'Food') return grocery;
    if (label == 'Bills') return bills;
    if (label == 'Utilities & Bills') return bills;
    for (final category in values) {
      if (category.label == label) return category;
    }
    return null;
  }
}

/// 거래 품목과 검색 결과의 카테고리에 공통 16px 아이콘을 표시한다.
class AppCategoryIcon extends StatelessWidget {
  const AppCategoryIcon({super.key, required this.category});

  final String category;

  @override
  Widget build(BuildContext context) => AppIcon(
    category == 'Tax & Tip'
        ? AppIconData.discountPercentCircle
        : ItemCategory.fromLabel(category)?.icon ??
              AppIconData.horizontalMenuCircle,
    size: 16,
    color: AppPalette.neutral600,
  );
}
