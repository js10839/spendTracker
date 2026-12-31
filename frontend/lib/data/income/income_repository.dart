// KO: 예정 수입 조회·변경·삭제와 회차 확정, 실제 수입 등록을 가계부 API에 연결한다. | EN: Calls ledger APIs to list, update, delete, and confirm planned income and create received income records.

import '../../api/api_client.dart';
import '../../core/date_only.dart';
import '../../models/income_models.dart';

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

  /// 실제 입금 기록을 생성하지 않고 기존 급여 규칙의 다음 일정을 수정한다.
  Future<void> updatePaycheckPlan(String ledgerId, String planId, PaycheckPlanInput input) async {
    await api.putJson(['ledgers', ledgerId, 'income-plans', planId], body: {
      'expected_amount_cents': input.amountCents,
      'expected_date': calendarDateKey(input.expectedDate),
      'frequency': input.frequency,
      'from_name': input.fromName,
      'memo': input.memo,
    });
  }

  /// 예정 수입을 중단하고 이미 확정된 입금 기록은 유지한다.
  Future<void> deletePlan(String ledgerId, String planId) async {
    try {
      await api.deleteJson(['ledgers', ledgerId, 'income-plans', planId]);
    } on ApiException catch (error) {
      if (error.statusCode != 404) rethrow;
      // 응답이 유실된 삭제를 재시도했다면 활성 목록에서 사라졌는지 확인한다.
      if ((await listPlans(ledgerId)).any((plan) => plan.id == planId)) rethrow;
    }
  }

  /// 원래 예정일로 회차를 지정하고 실제 표시일에 입금을 확정한다.
  Future<void> confirmPlan(String ledgerId, IncomePlan plan, {int? amountCents}) async {
    await api.postJson(['ledgers', ledgerId, 'income-plans', plan.id, 'confirm'], body: {'expected_date': calendarDateKey(plan.expectedDate), 'received_at': calendarDateKey(plan.displayDate), 'amount_cents': ?amountCents});
  }

  /// 실제 수입을 기록하며 반복 급여의 다음 회차는 서버가 생성한다.
  Future<void> createRecord(String ledgerId, IncomeRecordInput input) async {
    final expectedDate = input.expectedDate;
    await api.postJson(['ledgers', ledgerId, 'income-records'], body: {
      'income_type': input.type,
      'amount_cents': input.amountCents,
      'received_at': calendarDateKey(input.date),
      if (expectedDate != null) 'expected_date': calendarDateKey(expectedDate),
      'frequency': input.frequency,
      if (input.fromName != null) 'from_name': input.fromName,
      if (input.paymentMethodId != null) 'applied_to': input.paymentMethodId,
      if (input.memo != null) 'memo': input.memo,
    });
  }
}
