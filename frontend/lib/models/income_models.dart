// KO: 서버가 보내는 예정 수입 회차와 급여 일정 수정·실제 수입 입력에 사용하는 요청 데이터를 정의한다. | EN: Defines planned income responses and payloads for updating paycheck schedules or recording received income.

import '../core/date_only.dart';

/// 서버가 제공하는 다음 수입 예정 회차다.
class IncomePlan {
  const IncomePlan({required this.id, required this.type, required this.amountCents, required this.frequency, required this.expectedDate, required this.displayDate, this.fromName, this.memo});
  final String id, type, frequency;
  final String? fromName, memo;
  final int amountCents;
  final DateTime expectedDate, displayDate;

  /// 예정일과 은행 영업일로 조정된 표시일을 구분한다.
  factory IncomePlan.fromJson(Map<String, dynamic> json) => IncomePlan(
    id: json['id'] as String,
    type: json['income_type'] as String,
    fromName: json['from_name'] as String?,
    memo: json['memo'] as String?,
    amountCents: json['expected_amount_cents'] as int,
    frequency: json['frequency'] as String,
    expectedDate: parseCalendarDate(json['next_expected_date'] as String),
    displayDate: parseCalendarDate((json['adjusted_expected_date'] ?? json['next_expected_date']) as String),
  );
}

/// 저장된 급여 규칙을 수정하는 데 필요한 값이다.
class PaycheckPlanInput {
  const PaycheckPlanInput({required this.amountCents, required this.expectedDate, required this.frequency, required this.fromName, this.memo});

  final int amountCents;
  final DateTime expectedDate;
  final String frequency, fromName;
  final String? memo;
}

/// 수입 입력 화면에서 검증한 실제 입금 정보다.
class IncomeRecordInput {
  const IncomeRecordInput({required this.type, required this.amountCents, required this.date, required this.frequency, this.fromName, this.paymentMethodId, this.memo, this.expectedDate});

  final String type, frequency;
  final int amountCents;
  final DateTime date;
  final DateTime? expectedDate;
  final String? fromName, paymentMethodId, memo;
}
