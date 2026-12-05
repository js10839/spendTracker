import 'package:flutter/foundation.dart';

/// 지출 저장 결과를 유지 중인 탭에 알린다.
final ValueNotifier<int> expenseRevision = ValueNotifier<int>(0);

/// 저장에 성공한 지출을 달력과 대시보드에서 다시 읽게 한다.
void notifyExpenseChanged() => expenseRevision.value++;
