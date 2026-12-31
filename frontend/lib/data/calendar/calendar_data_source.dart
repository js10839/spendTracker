// KO: 가계부 ID·기준 날짜·선택 결제수단으로 한 기간의 달력 데이터를 조회하는 공통 계약을 정의한다. | EN: Defines how callers load one aggregated calendar period by ledger, anchor date, and optional payment method.

import '../../models/calendar_models.dart';

/// Backend selects, filters and aggregates the full window in one request.
abstract interface class CalendarDataSource {
  Future<CalendarPeriod> loadCalendar({
    required String ledgerId,
    required DateTime anchorDate,
    String? paymentMethodId,
  });

}
