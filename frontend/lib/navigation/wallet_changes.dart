// KO: 카드 등록·수정·삭제를 유지 중인 탭에 알려 결제수단과 달력·대시보드 데이터를 갱신하게 한다. | EN: Broadcasts wallet mutations so mounted tabs refresh payment methods and dependent calendar or Dashboard data.

import 'package:flutter/foundation.dart';

/// 현재 앱 실행 중 결제수단 변경을 유지된 탭에 알린다.
final ValueNotifier<int> walletRevision = ValueNotifier<int>(0);

/// 서버 저장 성공 후 탭들이 오래된 데이터를 다시 읽도록 표시한다.
void notifyWalletChanged() => walletRevision.value++;
