// KO: 수입 저장이나 급여 확정 결과를 유지 중인 탭에 알려 수입 데이터를 새로고침하게 한다. | EN: Broadcasts saved income and paycheck confirmations so mounted tabs refresh their income data.

import 'package:flutter/foundation.dart';

/// 저장이 끝난 수입 변경을 유지 중인 탭에 알린다.
final ValueNotifier<int> incomeRevision = ValueNotifier<int>(0);

/// API 성공 후 수입 목록과 집계를 다시 읽도록 표시한다.
void notifyIncomeChanged() => incomeRevision.value++;
