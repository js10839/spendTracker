import 'package:flutter/foundation.dart';

/// 현재 앱 실행 중 결제수단 변경을 유지된 탭에 알린다.
final ValueNotifier<int> walletRevision = ValueNotifier<int>(0);

/// 서버 저장 성공 후 탭들이 오래된 데이터를 다시 읽도록 표시한다.
void notifyWalletChanged() => walletRevision.value++;
