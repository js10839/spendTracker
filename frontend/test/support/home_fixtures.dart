import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/calendar/calendar_access.dart';
import 'package:spending_tracker/calendar/calendar_controller.dart';
import 'package:spending_tracker/calendar/calendar_dates.dart';
import 'package:spending_tracker/calendar/calendar_models.dart';
import 'package:spending_tracker/data/ledgers/ledger_repository.dart';
import 'package:spending_tracker/design_system/tokens.dart';

import 'calendar_fixtures.dart';

typedef HomeFixtureTransaction = ({
  int card,
  int cents,
  String merchant,
  int itemCount,
});

typedef HomeFixtureItem = ({String name, String category, int cents});

/// 홈 위젯 테스트에서 사용하는 고정 거래를 제공한다.
abstract final class HomeFixtureData {
  static const cardNames = ['All', 'Chase', 'Amex', 'Cash', 'BofA'];
  static const cardColors = [
    AppPalette.purple500,
    AppPalette.accentBlue,
    AppPalette.accentSky,
    AppPalette.accentOrange,
    AppPalette.accentPink,
  ];
  static const closingDays = <int?>[null, 5, 15, null, null];

  /// All은 집계 필터이므로 실제 결제수단 선택에서는 제외한다.
  static List<CalendarPaymentMethod> get paymentMethods => [
    for (var index = 1; index < cardNames.length; index++)
      CalendarPaymentMethod(
        id: '$index',
        name: cardNames[index],
        type: closingDays[index] == null ? 'cash-like' : 'credit',
        closingDay: closingDays[index],
        color:
            '#${cardColors[index].toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}',
      ),
  ];
  static const amounts = [81245, 48230, 19415, 8000, 4780];
  // Figma의 수입 예시는 결제수단이 지정되지 않은 전체 수입이다.
  static const incomeRecords = <({int? card, int cents})>[
    (card: null, cents: 76745),
  ];

  /// 전체 또는 선택한 결제수단에 연결된 예시 수입을 합산한다.
  static int incomeFor(int card) => incomeRecords
      .where((income) => card == 0 || income.card == card)
      .fold(0, (sum, income) => sum + income.cents);
  static const initialNote = 'Costco run for the party this weekend';
  static const dailyAmounts = <int, int>{
    1: 48,
    2: 15,
    4: 71,
    5: 412,
    6: 24,
    8: 70,
    10: 67,
    12: 32,
    14: 66,
    15: 356,
    16: 62,
    17: 27,
    19: 195,
    20: 5,
    21: 12,
    22: 60,
    23: 18,
    24: 40,
  };
  static final dailyDots = <int, List<Color>>{
    1: [AppPalette.accentSky, AppTokens.brandLime.withValues(alpha: 0.50)],
    2: [AppPalette.accentSky],
    4: [AppPalette.accentBlue, AppPalette.accentSky],
    6: [AppPalette.accentOrange],
    8: [AppPalette.accentBlue, AppPalette.accentOrange, AppPalette.accentSky],
    10: [AppPalette.accentSky, AppTokens.brandLime.withValues(alpha: 0.50)],
    12: [AppPalette.accentSky],
    14: [AppPalette.accentBlue, AppPalette.accentSky],
    16: [AppPalette.accentBlue, AppPalette.accentSky],
    17: [AppPalette.accentSky, AppPalette.accentOrange],
    19: [AppPalette.accentBlue, AppPalette.accentSky, AppPalette.accentPink],
    20: [AppPalette.accentSky],
    21: [AppPalette.accentOrange],
    22: [AppPalette.accentSky],
    23: [AppPalette.accentSky],
    24: [AppPalette.accentBlue, AppPalette.accentSky, AppPalette.accentPink],
  };

  /// 홈 예시 거래를 결제수단별로 나눠 API의 payment_method_id 필터를 흉내 낸다.
  static List<HomeFixtureTransaction> transactionsFor(DateTime date) {
    if (date.year != 2026 || date.month != 8) return [];
    if (date.day == 24) {
      return const [
        (card: 1, cents: 2213, merchant: 'Target', itemCount: 4),
        (card: 2, cents: 3907, merchant: 'Sweetgreen', itemCount: 5),
        (card: 4, cents: 2500, merchant: 'Shell', itemCount: 4),
      ];
    }
    final cards = [
      for (var card = 1; card < cardColors.length; card++)
        if (dailyDots[date.day]?.contains(cardColors[card]) ?? false) card,
    ];
    if (cards.isEmpty) return [];
    final cents = (dailyAmounts[date.day] ?? 0) * 100;
    final share = cents ~/ cards.length;
    return [
      for (var index = 0; index < cards.length; index++)
        (
          card: cards[index],
          cents: share + (index == 0 ? cents % cards.length : 0),
          merchant: 'Expense',
          itemCount: 1,
        ),
    ];
  }

  /// 예시 거래의 품목 합계가 가게별 금액과 일치하도록 유지한다.
  static List<HomeFixtureItem> itemsFor(HomeFixtureTransaction transaction) =>
      switch (transaction.merchant) {
        'Target' => const [
          (name: 'Groceries', category: 'Food', cents: 949),
          (name: 'Home supplies', category: 'Living', cents: 499),
          (name: 'Snacks', category: 'Food', cents: 425),
          (name: 'Tax', category: 'Tax & Tip', cents: 340),
        ],
        'Sweetgreen' => const [
          (name: 'Harvest bowl', category: 'Dining', cents: 1495),
          (name: 'Drink', category: 'Dining', cents: 395),
          (name: 'Side', category: 'Dining', cents: 795),
          (name: 'Cookie', category: 'Dining', cents: 450),
          (name: 'Tax & Tip', category: 'Tax & Tip', cents: 772),
        ],
        'Shell' => const [
          (name: 'Gas', category: 'Transport', cents: 1800),
          (name: 'Car wash', category: 'Transport', cents: 500),
          (name: 'Snack', category: 'Food', cents: 150),
          (name: 'Tax', category: 'Tax & Tip', cents: 50),
        ],
        _ => [
          (
            name: transaction.merchant,
            category: 'Expense',
            cents: transaction.cents,
          ),
        ],
      };
}

/// 예시 거래를 회원 달력 API 형태로 제공해 화면 동작을 검증한다.
void installHomeFixture() {
  final previous = CalendarAccess.instance;
  final api = ApiClient(
    baseUrl: Uri.parse('https://example.test'),
    accessToken: () => 'test',
    client: MockClient((request) async {
      final path = request.url.path;
      if (path == '/ledgers') {
        return http.Response('[{"id":"personal","name":"Personal"}]', 200);
      }
      if (path == '/categories') {
        return http.Response(
          jsonEncode([
            for (final name in [
              'Food',
              'Living',
              'Dining',
              'Transport',
              'Expense',
            ])
              {'id': name, 'name': name},
          ]),
          200,
        );
      }
      if (path.endsWith('/transactions/search')) {
        return http.Response(
          jsonEncode({
            'matched_dates': ['2026-08-24'],
            'item_count': 1,
            'store_count': 1,
            'matched_items_total_cents': 949,
            'items': [
              {
                'item_id': '24-0-0',
                'transaction_id': '24-0',
                'name': 'Groceries',
                'merchant': 'Target',
                'category_name': 'Food',
                'transacted_at': '2026-08-24',
                'amount_cents': 949,
                'matched_fields': ['item'],
              },
            ],
          }),
          200,
        );
      }
      return http.Response('[]', 200);
    }),
  );
  final source = FakeCalendarDataSource()
    ..loader = (request) async {
      final anchor = request.anchorDate;
      final card = int.tryParse(request.paymentMethodId ?? '') ?? 0;
      final first = DateTime.utc(anchor.year, anchor.month);
      final last = DateTime.utc(anchor.year, anchor.month + 1, 0);
      final methods = [
        for (final method in HomeFixtureData.paymentMethods)
          {
            'id': method.id,
            'name': method.name,
            'color': method.color,
            'type': method.type,
            'closing_day': method.closingDay,
          },
      ];
      final json = calendarJson(
        start: calendarDateKey(first),
        end: calendarDateKey(last),
        previous: calendarDateKey(first.subtract(const Duration(days: 1))),
        next: calendarDateKey(last.add(const Duration(days: 1))),
        card: request.paymentMethodId,
      );
      json['payment_methods'] = methods;
      json['cards'] = methods
          .where((method) => method['type'] == 'credit')
          .toList();
      if (card > 0 && methods[card - 1]['type'] != 'credit') {
        json['mode'] = 'cash';
      }
      if (anchor.year == 2026 && anchor.month == 8) {
        for (final day in (json['days'] as List<Map<String, dynamic>>)) {
          final date = parseCalendarDate(day['date'] as String);
          final transactions = HomeFixtureData.transactionsFor(date);
          day['transactions'] = [
            for (final (index, transaction) in transactions.indexed)
              if (card == 0 || card == transaction.card)
                {
                  'id': '${date.day}-$index',
                  'ledger_id': 'personal',
                  'merchant': transaction.merchant,
                  'payment_method_id': '${transaction.card}',
                  'total_cents': transaction.cents,
                  'transacted_at': calendarDateKey(date),
                  'source': 'manual',
                  'tax_cents': 0,
                  'tip_cents': 0,
                  'memo': transaction.merchant == 'Target'
                      ? HomeFixtureData.initialNote
                      : null,
                  'items': [
                    for (final (itemIndex, item) in HomeFixtureData.itemsFor(
                      transaction,
                    ).indexed)
                      {
                        'id': '${date.day}-$index-$itemIndex',
                        'name': item.name,
                        'amount_cents': item.cents,
                        'category_id': item.category,
                      },
                  ],
                },
          ];
          day['spending_cents'] = date.day == 24
              ? HomeFixtureData.amounts[card]
              : 0;
          day['received_income_cents'] = date.day == 24
              ? HomeFixtureData.incomeFor(card)
              : 0;
        }
      }
      return CalendarPeriod.fromJson(json);
    };
  CalendarAccess.instance = _HomeFixtureAccess(
    ledgers: LedgerRepository(api),
    dataSource: source,
  );
  addTearDown(() {
    CalendarAccess.instance = previous;
    api.close();
  });
}

class _HomeFixtureAccess extends CalendarAccess {
  const _HomeFixtureAccess({required super.ledgers, required super.dataSource});

  @override
  Future<CalendarController> open() async {
    final controller = CalendarController(
      ledgerId: await loadLedgerId(),
      dataSource: dataSource,
      clock: () => DateTime.utc(2026, 8, 24),
    );
    await controller.refresh();
    return controller;
  }
}
