import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spending_tracker/notifications/notification_history.dart';

void main() {
  test('예정 시각이 지난 계정별 알림만 표시하고 읽음 및 미래 취소를 보존한다', () async {
    SharedPreferences.setMockInitialValues({});
    final history = NotificationHistory.instance;
    final now = DateTime.utc(2026, 11, 30, 12);
    await history.record('a', 'past', 'Past', 'Body', now.subtract(const Duration(hours: 1)));
    await history.record('a', 'future', 'Future', 'Body', now.add(const Duration(hours: 1)));
    await history.record('b', 'other', 'Other', 'Body', now.subtract(const Duration(hours: 1)));
    expect((await history.visible('a', now)).map((e) => e['title']), ['Past']);
    await history.markAllRead('a', now);
    await history.record('a', 'past', 'Past', 'Body', now.subtract(const Duration(hours: 1)));
    expect((await history.visible('a', now)).single['read'], isTrue);
    await history.removeFuture('a', now);
    expect((await history.visible('a', now.add(const Duration(days: 1)))).map((e) => e['title']), ['Past']);
    expect((await history.visible('b', now)).single['title'], 'Other');
  });
}
