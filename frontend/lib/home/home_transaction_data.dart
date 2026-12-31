// KO: 달력 거래를 홈 표시 모델 또는 편집 폼 초안으로 바꾸고 결제수단·카테고리·품목 ID를 연결한다. | EN: Maps calendar transactions to Home display rows or edit drafts, resolving payment methods and categories and preserving item IDs.

import 'package:flutter/material.dart';

import '../models/calendar_models.dart';
import '../design_system/tokens.dart';
import '../models/manual_transaction.dart';
import 'home_transaction_models.dart';

/// 서버 거래의 결제수단과 카테고리를 실제 조회 결과로 연결한다.
List<HomeTransactionData> memberHomeTransactions(CalendarDay? day, Iterable<CalendarPaymentMethod> methods, Map<String, String> categories) {
  final byId = {for (final method in methods) method.id: method};
  return [for (final transaction in day?.transactions ?? <CalendarTransaction>[]) HomeTransactionData(
    id: transaction.id, merchant: transaction.merchant?.trim().isNotEmpty == true ? transaction.merchant! : 'Expense', cents: transaction.totalCents,
    method: _memberMethod(transaction.paymentMethodId, byId[transaction.paymentMethodId]),
    itemCount: transaction.items.length, memo: transaction.memo,
    items: [
      for (final item in transaction.items) HomeTransactionItem(item.id, item.name, categories[item.categoryId], item.amountCents),
      // 세금과 팁은 실제 품목 UUID와 구분되는 표시용 행이다.
      if (transaction.taxCents != 0) HomeTransactionItem('tax', 'Tax', 'Tax & Tip', transaction.taxCents),
      if (transaction.tipCents != 0) HomeTransactionItem('tip', 'Tip', 'Tax & Tip', transaction.tipCents),
    ],
  )];
}

/// 표시용 Tax·Tip 행과 구분해 편집 폼에 서버의 품목 ID를 전달한다.
ManualTransaction memberExpenseDraft(CalendarTransaction transaction) => ManualTransaction(
  date: transaction.date,
  paymentMethodId: transaction.paymentMethodId,
  merchant: transaction.merchant ?? '',
  items: [
    for (final item in transaction.items) ManualTransactionItem(
      id: item.id,
      name: item.name,
      categoryId: item.categoryId,
      amountCents: item.amountCents,
    ),
  ],
  taxCents: transaction.taxCents,
  tipCents: transaction.tipCents,
  memo: transaction.memo ?? '',
);

/// 서버에서 반환된 색상과 이름만 사용해 결제수단을 표현한다.
HomeTransactionMethod _memberMethod(String id, CalendarPaymentMethod? method) {
  final value = method?.color;
  final color = value != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value) ? Color(int.parse('FF${value.substring(1)}', radix: 16)) : AppTokens.textSecondary;
  return HomeTransactionMethod(id, method?.name ?? '', color);
}
