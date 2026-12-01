import '../../api/api_client.dart';
import '../../calendar/calendar_dates.dart';

/// 서버가 제공하는 다음 수입 예정 회차다.
class IncomePlan {
  const IncomePlan({required this.id, required this.type, required this.amountCents, required this.frequency, required this.expectedDate, required this.displayDate, this.fromName});
  final String id, type, frequency;
  final String? fromName;
  final int amountCents;
  final DateTime expectedDate, displayDate;

  /// 예정일과 은행 영업일로 조정된 표시일을 구분한다.
  factory IncomePlan.fromJson(Map<String, dynamic> json) => IncomePlan(
    id: json['id'] as String,
    type: json['income_type'] as String,
    fromName: json['from_name'] as String?,
    amountCents: json['expected_amount_cents'] as int,
    frequency: json['frequency'] as String,
    expectedDate: parseCalendarDate(json['next_expected_date'] as String),
    displayDate: parseCalendarDate((json['adjusted_expected_date'] ?? json['next_expected_date']) as String),
  );
}

/// 수입 예정 조회와 확정을 화면과 분리한다.
class IncomeRepository {
  const IncomeRepository(this.api);
  final ApiClient api;

  /// 활성 수입의 다음 예정 회차를 불러온다.
  Future<List<IncomePlan>> listPlans(String ledgerId) async {
    final json = await api.getJson(['ledgers', ledgerId, 'income-plans']);
    if (json is! List) throw const FormatException('Expected income plan list');
    return json.map((item) => IncomePlan.fromJson(item as Map<String, dynamic>)).toList();
  }

  /// 원래 예정일로 회차를 지정하고 실제 표시일에 입금을 확정한다.
  Future<void> confirmPlan(String ledgerId, IncomePlan plan) async {
    await api.postJson(['ledgers', ledgerId, 'income-plans', plan.id, 'confirm'], body: {'expected_date': calendarDateKey(plan.expectedDate), 'received_at': calendarDateKey(plan.displayDate)});
  }
}
