// KO: 현재 회원의 로컬 알림을 Today와 Earlier로 나눠 보여주고 전체 읽음 처리를 연결한다. | EN: Groups the signed-in user's local notifications into Today and Earlier and supports marking them all read.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth/auth_service.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../notifications/notification_history.dart';

/// 이 기기에 예약된 알림의 로컬 내역을 표시한다.
class ProfileNotificationsPage extends StatefulWidget {
  const ProfileNotificationsPage({super.key});
  @override
  State<ProfileNotificationsPage> createState() => _ProfileNotificationsPageState();
}

class _ProfileNotificationsPageState extends State<ProfileNotificationsPage> {
  List<Map<String, dynamic>> _entries = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// 현재 회원의 표시 가능한 로컬 내역을 불러온다.
  Future<void> _load() async {
    final userId = AuthService.instance.currentUserId;
    if (userId == null) return;
    final entries = await NotificationHistory.instance.visible(
      userId,
      DateTime.now(),
    );
    if (mounted && AuthService.instance.currentUserId == userId) {
      setState(() => _entries = entries);
    }
  }

  /// 표시 가능한 알림을 읽음으로 표시한다.
  Future<void> _markAllRead() async {
    final userId = AuthService.instance.currentUserId;
    if (userId == null) return;
    await NotificationHistory.instance.markAllRead(userId, DateTime.now());
    await _load();
  }

  /// 로컬 시각을 기준으로 오늘 내역을 구분한다.
  bool _isToday(Map<String, dynamic> entry, DateTime now) {
    final date = DateTime.parse(entry['scheduledAt'] as String).toLocal();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  /// 알림 시간을 당일 시각 또는 날짜로 표시한다.
  String _meta(BuildContext context, Map<String, dynamic> entry, bool today) {
    final date = DateTime.parse(entry['scheduledAt'] as String).toLocal();
    if (today) {
      return MaterialLocalizations.of(context)
          .formatTimeOfDay(TimeOfDay.fromDateTime(date));
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = _entries.where((entry) => _isToday(entry, now)).toList();
    final earlier = _entries.where((entry) => !_isToday(entry, now)).toList();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppTokens.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              6,
              AppSpacing.xl,
              AppSpacing.lg,
            ),
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) => SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(36).clamp(36.0, double.infinity),
                    child: NavigationToolbar(
                      centerMiddle: true,
                      middleSpacing: AppSpacing.sm,
                      leading: Center(
                        widthFactor: 1,
                        child: AppBackButton(onPressed: () => Navigator.pop(context)),
                      ),
                      middle: Text(
                        'Notifications',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.heading3,
                      ),
                      // 큰 글자에서도 제목 자리를 남기고 버튼 문구는 한 줄로 표시한다.
                      trailing: GestureDetector(
                        onTap: _entries.isEmpty ? null : _markAllRead,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Mark all read',
                              maxLines: 1,
                              softWrap: false,
                              style: AppTypography.caption,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                Expanded(
                  child: ListView(
                    children: [
                      for (final group in [
                        ('Today', today, true),
                        ('Earlier', earlier, false),
                      ])
                        if (group.$2.isNotEmpty) ...[
                          Text(group.$1, style: AppTypography.heading3),
                          const SizedBox(height: AppSpacing.md),
                          for (final entry in group.$2) ...[
                            Container(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: AppTokens.borderSubtle,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.lg,
                                ),
                              ),
                              child: AppNotification(
                                title: entry['title'] as String,
                                body: entry['body'] as String,
                                meta: _meta(context, entry, group.$3),
                                type: AppNotificationType.cardClosing,
                                unread: entry['read'] != true,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                        ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
