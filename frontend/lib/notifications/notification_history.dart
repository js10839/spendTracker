// KO: 계정별 로컬 알림 내역을 저장하고 예약 시각이 지난 항목의 표시와 읽음 상태를 관리한다. | EN: Persists per-account local notification history and manages visibility and read status for due entries.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 이 기기에서 예약한 알림의 내역과 읽음 상태를 보관한다.
class NotificationHistory {
  NotificationHistory._();
  static final instance = NotificationHistory._();
  Future<void> _queue = Future.value();

  /// 계정별 내역을 읽고 예정 시각이 지난 항목만 최신순으로 반환한다.
  Future<List<Map<String, dynamic>>> visible(String userId, DateTime now) async {
    await _queue;
    final prefs = await SharedPreferences.getInstance();
    final entries = _read(prefs, userId).values.where((entry) => !DateTime.parse(entry['scheduledAt'] as String).isAfter(now)).toList();
    entries.sort((a, b) => (b['scheduledAt'] as String).compareTo(a['scheduledAt'] as String));
    return entries;
  }

  /// 예약 성공 항목을 기록하며 기존 읽음 상태를 유지한다.
  Future<void> record(String userId, String key, String title, String body, DateTime scheduledAt) => _update(userId, (entries) {
    entries[key] = {'title': title, 'body': body, 'scheduledAt': scheduledAt.toUtc().toIso8601String(), 'read': entries[key]?['read'] == true};
  });

  /// 취소된 미래 예약을 내역에서도 제거한다.
  Future<void> removeFuture(String userId, DateTime now, {String? key}) => _update(userId, (entries) {
    entries.removeWhere((id, entry) => (key == null || id == key) && DateTime.parse(entry['scheduledAt'] as String).isAfter(now));
  });

  /// 현재 시각까지의 내역만 읽음으로 변경한다.
  Future<void> markAllRead(String userId, DateTime now) => _update(userId, (entries) {
    for (final entry in entries.values) {
      if (!DateTime.parse(entry['scheduledAt'] as String).isAfter(now)) entry['read'] = true;
    }
  });

  /// 내역의 읽기와 쓰기를 직렬화해 예약 동기화와 읽음 처리가 충돌하지 않게 한다.
  Future<void> _update(String userId, void Function(Map<String, Map<String, dynamic>>) change) {
    final result = _queue.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final entries = _read(prefs, userId);
      change(entries);
      await prefs.setString('notification_history_$userId', jsonEncode(entries));
    });
    _queue = result.catchError((Object _) {});
    return result;
  }

  /// 저장된 계정별 JSON을 내역 맵으로 변환한다.
  Map<String, Map<String, dynamic>> _read(SharedPreferences prefs, String userId) {
    final raw = jsonDecode(prefs.getString('notification_history_$userId') ?? '{}') as Map<String, dynamic>;
    return raw.map((key, value) => MapEntry(key, Map<String, dynamic>.from(value as Map)));
  }
}
