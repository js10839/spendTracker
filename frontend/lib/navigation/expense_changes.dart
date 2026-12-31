// KO: 지출 저장·수정 등 변경을 알리고 유지 중인 탭이 거래 데이터를 다시 조회할 수 있게 한다. | EN: Broadcasts expense changes so mounted tabs can reload their transaction data.

import 'package:flutter/foundation.dart';

/// 지출 저장 결과를 유지 중인 탭에 알린다.
final ValueNotifier<int> expenseRevision = ValueNotifier<int>(0);

/// 저장에 성공한 지출을 달력과 대시보드에서 다시 읽게 한다.
void notifyExpenseChanged() => expenseRevision.value++;
