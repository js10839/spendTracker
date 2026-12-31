// KO: 카드 마감일과 권한을 기준으로 로컬 알림을 예약·취소하고 알림 탭에서 선택할 카드를 전달한다. | EN: Schedules or cancels local reminders based on closing dates and permissions and exposes the tapped card for navigation.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../auth/auth_service.dart';
import '../calendar/calendar_access.dart';
import '../core/date_only.dart';
import '../models/calendar_models.dart';
import 'notification_history.dart';

/// 카드 마감일의 기기별 알림 권한과 예약을 관리한다.
class CardReminders {
  CardReminders._();
  @visibleForTesting
  CardReminders.testing();
  static final instance = CardReminders._();
  final _notifications = FlutterLocalNotificationsPlugin();
  Future<void>? _initializing;
  Future<void> _queue = Future.value();
  String? _pendingCardId;
  String? _pendingUserId;
  bool Function()? onNotificationTap;
  final _cardTaps = ValueNotifier<int>(0);

  /// 이미 열려 있는 홈에도 알림 카드가 바뀌었음을 전달한다.
  Listenable get cardTaps => _cardTaps;

  /// 알림 플러그인과 알림 선택 시 사용할 카드 식별자를 준비한다.
  Future<void> initialize() => _initializing ??= _initialize();

  Future<void> _initialize() async {
    tz_data.initializeTimeZones();
    // TODO: Android 알림 전용 단색 아이콘이 준비되면 기본 앱 아이콘을 교체한다.
    await _notifications.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'), iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false)),
      onDidReceiveNotificationResponse: (response) => handleNotificationTap(response.payload),
    );
    final launch = await _notifications.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) _setPending(launch?.notificationResponse?.payload);
  }

  /// 실행 중에는 현재 계정의 알림만 홈으로 보내고 홈이 준비되면 카드를 소비한다.
  void handleNotificationTap(String? payload) {
    final userId = AuthService.instance.currentUserId;
    if (userId == null || !_setPending(payload, userId: userId)) return;
    if (onNotificationTap?.call() == true) _cardTaps.value++;
  }

  /// 알림에서 온 카드가 현재 계정에 속할 때만 전달한다.
  String? takePendingCard(String userId) {
    final card = _pendingUserId == userId ? _pendingCardId : null;
    _pendingUserId = null;
    _pendingCardId = null;
    return card;
  }

  /// 기기가 전달한 알림 식별 정보를 메모리에 보관한다.
  bool _setPending(String? payload, {String? userId}) {
    final parts = payload?.split('|');
    if (parts == null || parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty || (userId != null && parts[0] != userId)) return false;
    _pendingUserId = parts[0];
    _pendingCardId = parts[1];
    return true;
  }

  /// 시스템 알림 권한을 요청하고 허용되면 계정별 동의를 기록한다.
  Future<bool> enable() async {
    await initialize();
    final userId = AuthService.instance.currentUserId;
    if (userId == null) return false;
    final allowed = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => (await _notifications.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.checkPermissions())?.isEnabled == true || (await _notifications.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, sound: true, badge: false) ?? false),
      TargetPlatform.android => await _notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.areNotificationsEnabled() == true || (await _notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission() ?? false),
      _ => false,
    };
    if (allowed && AuthService.instance.currentUserId == userId) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('card_reminders_enabled_$userId', true);
    } else if (AuthService.instance.currentUserId != userId) {
      return false;
    }
    return allowed;
  }

  /// 현재 회원이 이 기기에서 카드 알림에 동의했는지 확인한다.
  Future<bool> isEnabled() async {
    final userId = AuthService.instance.currentUserId;
    if (userId == null) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('card_reminders_enabled_$userId') == true;
  }

  /// 직렬 동기화로 중복 예약과 로그아웃 정리의 순서를 보장한다.
  Future<void> sync({List<CalendarPeriod> cached = const []}) => _enqueue(() => _sync(cached));

  Future<void> _enqueue(Future<void> Function() work) {
    final result = _queue.then((_) => work());
    _queue = result.catchError((Object _) {});
    return result;
  }

  /// All 달력 두 달을 받아 성공한 경우에만 예약을 갱신한다.
  Future<void> _sync(List<CalendarPeriod> cached) async {
    final userId = AuthService.instance.currentUserId;
    final access = CalendarAccess.instance;
    if (userId == null || access == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('card_reminders_enabled_$userId') != true) return;
    await initialize();
    final permission = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => (await _notifications.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.checkPermissions())?.isEnabled,
      TargetPlatform.android => await _notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.areNotificationsEnabled(),
      _ => false,
    };
    if (permission == false) {
      await _cancelAll(prefs, userId);
      return;
    }
    if (permission == null) return;
    final ledgers = await access.ledgers.list();
    if (ledgers.length != 1) throw StateError('Expected one accessible ledger');
    final now = DateTime.now();
    Future<CalendarPeriod> load(DateTime anchor) {
      for (final period in cached) {
        if (period.mode == 'all' && period.paymentMethodId == null && period.window.contains(anchor)) return Future.value(period);
      }
      return access.dataSource.loadCalendar(ledgerId: ledgers.single.id, anchorDate: anchor);
    }
    final periods = await Future.wait([load(DateTime(now.year, now.month, 1)), load(DateTime(now.year, now.month + 1, 1))]);
    if (AuthService.instance.currentUserId != userId) return;
    final zone = (await FlutterTimezone.getLocalTimezone()).identifier;
    final location = tz.getLocation(zone);
    final current = tz.TZDateTime.now(location);
    final next = <String, Map<String, dynamic>>{};
    final previous = Map<String, dynamic>.from(jsonDecode(prefs.getString('card_reminders_ids_$userId') ?? '{}') as Map);
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    for (final period in periods) {
      for (final day in period.days.values) {
        final date = reminderDate(day.date);
        final scheduled = tz.TZDateTime(location, date.year, date.month, date.day, 9);
        if (!scheduled.isAfter(current)) continue;
        for (final card in day.closingCards) {
          final key = '${card.id}|${calendarDateKey(day.date)}';
          final id = _notificationId('$userId|$key');
          final title = '${card.name} closes in 3 days';
          final body = 'Closes ${months[day.date.month - 1]} ${day.date.day}';
          final entry = {'id': id, 'title': title, 'body': body, 'zone': zone};
          next[key] = entry;
          if (jsonEncode(previous[key]) != jsonEncode(entry)) {
            await _notifications.zonedSchedule(id: id, title: title, body: body, scheduledDate: scheduled, notificationDetails: const NotificationDetails(android: AndroidNotificationDetails('card_closing', 'Card closing reminders', channelDescription: 'Reminders before card closing dates'), iOS: DarwinNotificationDetails()), androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, payload: '$userId|${card.id}');
            // 일부 예약이 실패해도 성공한 예약의 ID를 잃지 않는다.
            previous[key] = entry;
            await prefs.setString('card_reminders_ids_$userId', jsonEncode(previous));
          }
          // TODO: 예정 시각은 실제 OS 알림 전달을 보장하지 않으며 내역은 기기별로만 유지된다.
          await NotificationHistory.instance.record(userId, key, title, body, scheduled);
        }
      }
    }
    if (AuthService.instance.currentUserId != userId) return;
    for (final entry in previous.entries) {
      if (next.containsKey(entry.key)) continue;
      final closingDate = parseCalendarDate(entry.key.split('|').last);
      final reminder = reminderDate(closingDate);
      final previousZone = entry.value is Map ? (entry.value as Map)['zone'] as String? : null;
      final oldLocation = previousZone == null ? location : tz.getLocation(previousZone);
      final oldTime = tz.TZDateTime(oldLocation, reminder.year, reminder.month, reminder.day, 9);
      // 시간이 지난 알림은 알림 센터나 Android 지연 전달을 건드리지 않는다.
      if (oldTime.isAfter(tz.TZDateTime.now(oldLocation))) {
        await _notifications.cancel(id: entry.value is int ? entry.value as int : (entry.value as Map)['id'] as int);
        await NotificationHistory.instance.removeFuture(userId, DateTime.now(), key: entry.key);
      }
    }
    await prefs.setString('card_reminders_ids_$userId', jsonEncode(next));
    // TODO: 장기간 미접속과 다른 기기에서의 수정은 다음 동기화 전까지 반영되지 않는다.
  }

  /// 로그아웃한 계정의 로컬 알림을 정리한다.
  // TODO: Payday·Receipt 로컬 알림이 추가되면 종류별 취소로 분리한다.
  Future<void> clear(String userId) => _enqueue(() async {
    if (_pendingUserId == userId) takePendingCard(userId);
    final prefs = await SharedPreferences.getInstance();
    await initialize();
    await _cancelAll(prefs, userId);
  });

  /// 사용자가 알림을 거절하면 계정별 동의를 끄고 기존 예약을 취소한다.
  Future<void> disable() => _enqueue(() async {
    final userId = AuthService.instance.currentUserId;
    if (userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('card_reminders_enabled_$userId', false);
    await initialize();
    await _cancelAll(prefs, userId);
  });

  /// 현재 유일한 로컬 알림 종류인 카드 알림과 관리 목록을 지운다.
  Future<void> _cancelAll(SharedPreferences prefs, String userId) async {
    // TODO: Payday·Receipt 로컬 알림을 추가할 때 cancelAll을 종류별 취소로 바꾼다.
    await _notifications.cancelAll();
    await NotificationHistory.instance.removeFuture(userId, DateTime.now());
    await prefs.remove('card_reminders_ids_$userId');
  }

  /// 기기 예약에 사용할 일정별 정수 식별자를 만든다.
  int _notificationId(String value) {
    var hash = 2166136261;
    for (final byte in utf8.encode(value)) { hash = ((hash ^ byte) * 16777619) & 0xffffffff; }
    return hash & 0x7fffffff;
  }

  /// 서버가 준 마감일에서 시간대 변환 없이 달력 날짜 3일을 뺀다.
  @visibleForTesting
  static DateTime reminderDate(DateTime closingDate) => DateTime.utc(closingDate.year, closingDate.month, closingDate.day).subtract(const Duration(days: 3));
}
