import 'package:flutter/material.dart';

import '../calendar/calendar_models.dart';
import '../design_system/tokens.dart';
import '../models/manual_transaction.dart';
import 'home_preview_data.dart';
import 'home_transaction_models.dart';

/// 기존 게스트 예시를 거래 화면의 공통 데이터로 변환한다.
List<HomeTransactionData> previewHomeTransactions(DateTime date, int card) {
  const assets = ['', 'imgDayMethodChase.svg', 'imgDayMethodAmex.svg', 'imgDayMethodCash.svg', 'imgDayMethodDebit.svg'];
  final transactions = HomePreviewData.transactionsFor(date);
  return [for (final (index, transaction) in transactions.indexed) if (card == 0 || card == transaction.card) HomeTransactionData(
    id: '$index', merchant: transaction.merchant, cents: transaction.cents, itemCount: transaction.itemCount,
    method: HomeTransactionMethod('${transaction.card}', HomePreviewData.cardNames[transaction.card], HomePreviewData.cardColors[transaction.card], previewAsset: assets[transaction.card]),
    items: [for (final item in HomePreviewData.itemsFor(transaction)) HomeTransactionItem(item.name, item.category, item.cents)],
  )];
}

/// 서버 거래의 결제수단과 카테고리를 실제 조회 결과로 연결한다.
List<HomeTransactionData> memberHomeTransactions(CalendarDay? day, List<CalendarPaymentMethod> methods, Map<String, String> categories) {
  final byId = {for (final method in methods) method.id: method};
  return [for (final transaction in day?.transactions ?? <CalendarTransaction>[]) HomeTransactionData(
    id: transaction.id, merchant: transaction.merchant?.trim().isNotEmpty == true ? transaction.merchant! : 'Expense', cents: transaction.totalCents,
    method: _memberMethod(transaction.paymentMethodId, byId[transaction.paymentMethodId]),
    itemCount: transaction.items.length, memo: transaction.memo,
    items: [
      for (final item in transaction.items) HomeTransactionItem(item.name, categories[item.categoryId], item.amountCents),
      if (transaction.taxCents != 0) HomeTransactionItem('Tax', 'Tax & Tip', transaction.taxCents),
      if (transaction.tipCents != 0) HomeTransactionItem('Tip', 'Tax & Tip', transaction.tipCents),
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
