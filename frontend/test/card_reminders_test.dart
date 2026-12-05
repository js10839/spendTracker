import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/auth/auth_service.dart';
import 'package:spending_tracker/calendar/calendar_access.dart';
import 'package:spending_tracker/calendar/calendar_data_source.dart';
import 'package:spending_tracker/calendar/calendar_dates.dart';
import 'package:spending_tracker/calendar/calendar_models.dart';
import 'package:spending_tracker/data/ledgers/ledger_repository.dart';
import 'package:spending_tracker/models/ledger.dart';
import 'package:spending_tracker/notifications/card_reminders.dart';

class _Auth extends UnconfiguredAuthService {
  @override
  String? get currentUserId => 'member';
}
class _Ledgers extends LedgerRepository {
  _Ledgers() : super(ApiClient(baseUrl: Uri.parse('https://example.test'), accessToken: () => 'test'));
  @override
  Future<List<Ledger>> list() async => [const Ledger(id: 'ledger', name: 'Personal')];
}

class _Calendar implements CalendarDataSource {
  bool fail = false;
  String name = 'Chase';
  @override
  Future<CalendarPeriod> loadCalendar({required String ledgerId, required DateTime anchorDate, String? paymentMethodId}) async {
    if (fail) throw StateError('offline');
    expect(paymentMethodId, isNull);
    final start = DateTime.utc(anchorDate.year, anchorDate.month);
    final end = DateTime.utc(anchorDate.year, anchorDate.month + 1);
    final nextMonth = DateTime(DateTime.now().year, DateTime.now().month + 1);
    final cards = anchorDate.year == nextMonth.year && anchorDate.month == nextMonth.month
        ? [CalendarPaymentMethod(id: 'card', name: name, type: 'credit', color: '#5A8BFC', closingDay: 10)]
        : <CalendarPaymentMethod>[];
    return CalendarPeriod(window: CalendarWindow(start, end), previousAnchorDate: start.subtract(const Duration(days: 1)), nextAnchorDate: end, paymentMethods: cards, cards: cards, days: [CalendarDay(date: DateTime.utc(start.year, start.month, 10), transactions: [], dots: [], income: [], closingCards: cards, spendingCents: 0, receivedIncomeCents: 0)], mode: 'all');
  }
}

void main() {
  test('마감 3일 전은 월말과 윤년에도 달력 날짜를 기준으로 계산한다', () {
    expect(CardReminders.reminderDate(DateTime.utc(2027, 3, 1)), DateTime.utc(2027, 2, 26));
    expect(CardReminders.reminderDate(DateTime.utc(2028, 3, 1)), DateTime.utc(2028, 2, 27));
    expect(CardReminders.reminderDate(DateTime.utc(2027, 1, 1)), DateTime.utc(2026, 12, 29));
  });

  testWidgets('알림으로 앱을 새로 열면 홈 카드만 보관하고 실행 중 이동은 호출하지 않는다', (_) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => switch (call.method) {
      'initialize' => true,
      'getNotificationAppLaunchDetails' => {
        'notificationLaunchedApp': true,
        'notificationResponse': {'notificationId': 1, 'notificationResponseType': 0, 'payload': 'member|chase'},
      },
      _ => null,
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var warmTaps = 0;
    final reminders = CardReminders.testing()..onNotificationTap = () { warmTaps++; return true; };
    try {
      await reminders.initialize();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    expect(warmTaps, 0);
    expect(reminders.takePendingCard('member'), 'chase');
    expect(reminders.takePendingCard('member'), isNull);
  });

  testWidgets('예약을 재사용하고 조회 실패 시 유지하며 로그아웃에서 취소한다', (tester) async {
    final past = DateTime.now().subtract(const Duration(days: 10));
    final pastKey = 'past-card|${calendarDateKey(past)}';
    final now = DateTime.now();
    final futureKey = 'old-card|${calendarDateKey(DateTime(now.year, now.month + 1, 20))}';
    SharedPreferences.setMockInitialValues({'card_reminders_enabled_member': false, 'card_reminders_ids_member': jsonEncode({pastKey: {'id': 123, 'zone': 'America/New_York'}, futureKey: {'id': 124, 'zone': 'America/New_York'}})});
    final oldAuth = AuthService.instance;
    final oldAccess = CalendarAccess.instance;
    AuthService.instance = _Auth();
    final source = _Calendar();
    CalendarAccess.instance = CalendarAccess(ledgers: _Ledgers(), dataSource: source);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final calls = <String>[];
    final schedules = <Map<dynamic, dynamic>>[];
    final cancelled = <int>[];
    var osAllowed = true;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('dexterous.com/flutter/local_notifications'), (call) async {
      calls.add(call.method);
      if (call.method == 'zonedSchedule') schedules.add(call.arguments as Map<dynamic, dynamic>);
      if (call.method == 'cancel') cancelled.add((call.arguments as Map<dynamic, dynamic>)['id'] as int);
      if (call.method == 'initialize') return true;
      if (call.method == 'areNotificationsEnabled' || call.method == 'requestNotificationsPermission') return osAllowed;
      return null;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_timezone'), (_) async => 'America/New_York');
    addTearDown(() {
      AuthService.instance = oldAuth;
      CalendarAccess.instance = oldAccess;
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(const MethodChannel('dexterous.com/flutter/local_notifications'), null);
      messenger.setMockMethodCallHandler(const MethodChannel('flutter_timezone'), null);
    });
    final reminders = CardReminders.testing();
    await reminders.sync();
    expect(calls.where((call) => call == 'zonedSchedule'), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(await reminders.enable(), isTrue);
    expect(prefs.getBool('card_reminders_enabled_member'), isTrue);
    await reminders.sync();
    expect(calls.where((call) => call == 'zonedSchedule').length, 1);
    expect(cancelled, [124]);
    expect(schedules.single['scheduledDateTime'], endsWith('T09:00:00'));
    expect(schedules.single['timeZoneName'], 'America/New_York');
    expect(schedules.single['title'], 'Chase closes in 3 days');
    expect(schedules.single['body'], startsWith('Closes '));
    expect(schedules.single['body'], endsWith(' 10'));
    await reminders.sync();
    expect(calls.where((call) => call == 'zonedSchedule').length, 1);
    source.fail = true;
    await expectLater(reminders.sync(), throwsStateError);
    expect(cancelled, [124]);
    source.fail = false;
    source.name = 'Updated Chase';
    await reminders.sync();
    expect(calls.where((call) => call == 'zonedSchedule').length, 2);
    osAllowed = false;
    await reminders.sync();
    expect(calls.where((call) => call == 'cancelAll').length, 1);
    expect(prefs.getBool('card_reminders_enabled_member'), isTrue);
    osAllowed = true;
    await reminders.sync();
    expect(calls.where((call) => call == 'zonedSchedule').length, 3);
    await reminders.clear('member');
    expect(calls.where((call) => call == 'cancelAll').length, 2);
    expect(prefs.getBool('card_reminders_enabled_member'), isTrue);
    await reminders.disable();
    expect(prefs.getBool('card_reminders_enabled_member'), isFalse);
    await reminders.sync();
    expect(calls.where((call) => call == 'zonedSchedule').length, 3);
    debugDefaultTargetPlatformOverride = null;
  });
}
