import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_service.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../navigation/main_tab_switch.dart';
import '../notifications/card_reminders.dart';
import '../notifications/notification_history.dart';

/// 회원과 게스트의 프로필 및 설정 진입점을 표시한다.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.isMember});
  final bool isMember;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _signingOut = false;
  bool _openingNotifications = false;

  /// 회원의 알림 동의 상태에 따라 설정 시트 또는 내역을 연다.
  Future<void> _openNotifications() async {
    if (_openingNotifications) return;
    setState(() => _openingNotifications = true);
    try {
      final reminders = CardReminders.instance;
      final enabled = await reminders.isEnabled();
      if (!mounted) return;
      if (enabled) { _open(const _NotificationsPage()); return; }
      final accepted = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: AppTokens.background,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
        builder: (sheetContext) => SafeArea(child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Enable notifications?', style: AppTypography.heading2),
            const SizedBox(height: AppSpacing.lg),
            AppButton(label: 'Yes', onPressed: () => Navigator.pop(sheetContext, true)),
            const SizedBox(height: AppSpacing.sm),
            AppButton(label: 'No', variant: AppButtonVariant.surface, onPressed: () => Navigator.pop(sheetContext, false)),
          ]),
        )),
      );
      if (accepted != true || !mounted) return;
      final allowed = await reminders.enable();
      if (!mounted) return;
      if (!allowed) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enable notifications in your device settings.')));
        return;
      }
      try { await reminders.sync(); } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to schedule reminders. Please try again later.')));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to enable notifications. Please try again.')));
    } finally {
      if (mounted) setState(() => _openingNotifications = false);
    }
  }

  /// 세션 종료에 성공한 경우에만 온보딩으로 이동한다.
  Future<void> _signOut() async {
    final confirmed = await _confirm('Log out?', 'Are you sure you want to log out?', 'Log out');
    if (confirmed != true || !mounted) return;
    setState(() => _signingOut = true);
    try {
      final auth = AuthService.instance;
      if (auth is! SignOutService) throw StateError('Sign out is unavailable');
      final userId = auth.currentUserId;
      await (auth as SignOutService).signOut();
      // 로그아웃 실패 시 기존 알림을 보존하고 성공 후에만 예약을 정리한다.
      if (userId != null) {
        try { await CardReminders.instance.clear(userId); } catch (_) { debugPrint('Unable to clear card reminders after sign out.'); }
      }
      if (mounted) context.go('/onboarding');
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to log out. Please try again.')));
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  /// 공통 버튼을 사용해 임시 확인 대화상자를 표시한다.
  Future<bool?> _confirm(String title, String description, String action, {bool danger = false}) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppTokens.background,
      title: Text(title, style: AppTypography.heading2),
      content: Text(description, style: AppTypography.bodyMedium),
      actions: [
        AppButton(label: action, variant: danger ? AppButtonVariant.danger : AppButtonVariant.primary, onPressed: () => Navigator.pop(context, true)),
        const SizedBox(height: AppSpacing.sm),
        AppButton(label: 'Cancel', variant: AppButtonVariant.surface, onPressed: () => Navigator.pop(context, false)),
      ],
    ),
  );

  /// API 연결 전에는 안내만 보여주고 실제 변경은 수행하지 않는다.
  void _unavailable() => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Coming soon')));

  /// 관련 페이지를 현재 프로필 위에 연다.
  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      backgroundColor: AppTokens.background,
      body: SafeArea(bottom: false, child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), children: [
        _header(),
        const SizedBox(height: AppSpacing.lg),
        if (widget.isMember) _scans() else _guestCard(),
        const SizedBox(height: AppSpacing.lg),
        if (!widget.isMember) ...[
          // TODO: 게스트 SQLite 보관이 완성되면 실제 저장 안내를 연결한다.
          const _ProfileNotice(icon: Icons.phone_android, title: 'Saved on this phone only', subtitle: 'Sign in to keep your data if you switch or lose your phone.'),
          const SizedBox(height: 14),
        ],
        Row(children: [
          if (widget.isMember) ...[Expanded(child: _ProfileTile(icon: Icons.auto_awesome_outlined, title: 'Go Pro', onTap: () => _open(const _ProPage()))), const SizedBox(width: 10)],
          Expanded(child: _ProfileTile(icon: Icons.lock_outline, title: 'Privacy', onTap: _unavailable)),
          const SizedBox(width: 10),
          Expanded(child: _ProfileTile(icon: Icons.description_outlined, title: 'Terms', onTap: _unavailable)),
        ]),
        const SizedBox(height: AppSpacing.lg),
        _ProfileNotice(icon: Icons.shield_outlined, title: widget.isMember ? 'AI receipt notice' : 'AI Receipt Processing', subtitle: widget.isMember ? 'What we send to AI' : 'See what data we share with AI', onTap: _unavailable),
        if (widget.isMember) ...[const SizedBox(height: 14), _account()],
      ])),
      bottomNavigationBar: AppBottomNavigation(
        selectedIndex: 4,
        onSelected: (index) {
          if (index == 0) context.pop();
          if (index == 1 || index == 3) context.pop(MainTabSwitch(index));
        },
      ),
    ),
  );

  /// 인증 여부에 따른 상단 프로필 정보를 표시한다.
  Widget _header() => Row(children: [
    CircleAvatar(radius: 26, backgroundColor: AppTokens.brandPurple, child: Text(widget.isMember ? 'M' : 'G', style: AppTypography.heading3.copyWith(color: AppTokens.textInverse))),
    const SizedBox(width: AppSpacing.md),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Flexible(child: Text(widget.isMember ? 'Mellow Otter' : 'Guest', style: AppTypography.heading3, overflow: TextOverflow.ellipsis)), if (widget.isMember) ...[const SizedBox(width: AppSpacing.sm), InkWell(onTap: _unavailable, borderRadius: BorderRadius.circular(AppRadius.full), child: const CircleAvatar(radius: 14, backgroundColor: AppTokens.surface, child: Icon(Icons.edit_outlined, size: 16, color: AppTokens.textPrimary)))]]),
      if (widget.isMember) Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AppSpacing.xs), decoration: BoxDecoration(color: AppTokens.surface, borderRadius: BorderRadius.circular(AppRadius.full)), child: Text.rich(TextSpan(style: AppTypography.caption, children: [const TextSpan(text: 'Free plan'), TextSpan(text: ' · USD', style: TextStyle(color: AppTokens.textSecondary))]))) else Text('Not signed in', style: AppTypography.caption.copyWith(color: AppTokens.textSecondary)),
    ])),
    IconButton(onPressed: widget.isMember && !_openingNotifications ? _openNotifications : null, style: IconButton.styleFrom(backgroundColor: AppTokens.surface, fixedSize: const Size(44, 44)), icon: const Icon(Icons.notifications_none, size: 20)),
  ]);

  /// 실제 영수증 사용량이 연결되기 전 초기화 주기를 안내한다.
  Widget _scans() => _Surface(radius: AppRadius.xl, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    // TODO: 사용량 API의 remaining, limit, resets_at을 받아 잔여량과 진행 바를 표시한다.
    Text('Receipt scans left', style: AppTypography.bodyMedium.copyWith(color: AppTokens.textPrimary.withValues(alpha: .70))),
    const SizedBox(height: 10),
    Text('Resets on the 1st of each month', style: AppTypography.bodyMedium),
  ]));

  /// 게스트의 임시 가입 안내를 표시한다.
  Widget _guestCard() => _Surface(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('FREE TO JOIN', style: AppTypography.captionEyebrow.copyWith(color: AppTokens.textAccent)),
    const SizedBox(height: 14), Text('Create your account', style: AppTypography.heading1),
    const SizedBox(height: 14),
    for (final label in ['Back up your cards, calendar & receipts', 'Pick up where you left off on any device', '10 free AI receipt scans every month']) Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [const Icon(Icons.check_circle_outline, size: 20, color: AppTokens.brandPurple), const SizedBox(width: 10), Expanded(child: Text(label, style: AppTypography.bodyMedium))])),
    AppButton(label: 'Create account', onPressed: () => context.push('/login')),
    Center(child: TextButton(onPressed: () => context.push('/login'), child: const Text('Already have an account? Log in'))),
  ]));

  /// 계정 작업을 목록으로 표시한다.
  Widget _account() => _Surface(padding: const EdgeInsets.only(top: AppSpacing.lg, left: AppSpacing.xl, right: AppSpacing.xl, bottom: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('ACCOUNT', style: AppTypography.captionEyebrow.copyWith(color: AppTokens.textAccent)),
    _ProfileRow(title: 'Email', trailing: AuthService.instance.currentEmail ?? '', onTap: null),
    _ProfileRow(title: 'Recover deleted data', onTap: () => _open(_RecoveryPage(email: AuthService.instance.currentEmail))),
    _ProfileRow(title: 'Log out', onTap: _signingOut ? null : _signOut),
    _ProfileRow(title: 'Delete account', onTap: () async { await _confirm('Delete your account?', "This permanently deletes all your expenses, cards, categories and receipt images. This can't be undone.", 'Yes, delete everything', danger: true); }),
  ]));
}

/// 이 기기에 예약된 알림의 로컬 내역을 표시한다.
class _NotificationsPage extends StatefulWidget {
  const _NotificationsPage();
  @override
  State<_NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<_NotificationsPage> {
  List<Map<String, dynamic>> _entries = [];

  @override
  void initState() { super.initState(); _load(); }

  /// 현재 회원의 표시 가능한 로컬 내역을 불러온다.
  Future<void> _load() async {
    final userId = AuthService.instance.currentUserId;
    if (userId == null) return;
    final entries = await NotificationHistory.instance.visible(userId, DateTime.now());
    if (mounted && AuthService.instance.currentUserId == userId) setState(() => _entries = entries);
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
    return date.year == now.year && date.month == now.month && date.day == now.day;
  }

  /// 알림 시간을 당일 시각 또는 날짜로 표시한다.
  String _meta(BuildContext context, Map<String, dynamic> entry, bool today) {
    final date = DateTime.parse(entry['scheduledAt'] as String).toLocal();
    if (today) return MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(date));
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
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
      body: SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 6, AppSpacing.lg, AppSpacing.lg),
        child: Column(children: [
          Row(children: [
            SizedBox(width: 69, child: Align(alignment: Alignment.centerLeft, child: AppBackButton(onPressed: () => Navigator.pop(context)))),
            Expanded(child: Center(child: Text('Notifications', style: AppTypography.heading3))),
            SizedBox(width: 69, child: GestureDetector(onTap: _entries.isEmpty ? null : _markAllRead, child: Text('Mark all read', textAlign: TextAlign.end, style: AppTypography.caption))),
          ]),
          const SizedBox(height: AppSpacing.xl),
          Expanded(child: ListView(children: [
            for (final group in [('Today', today, true), ('Earlier', earlier, false)])
              if (group.$2.isNotEmpty) ...[
                Text(group.$1, style: AppTypography.heading3),
                const SizedBox(height: AppSpacing.md),
                for (final entry in group.$2) ...[
                  Container(decoration: BoxDecoration(border: Border.all(color: AppTokens.borderSubtle), borderRadius: BorderRadius.circular(AppRadius.lg)), child: AppNotification(title: entry['title'] as String, body: entry['body'] as String, meta: _meta(context, entry, group.$3), type: AppNotificationType.cardClosing, unread: entry['read'] != true)),
                  const SizedBox(height: AppSpacing.md),
                ],
              ],
          ])),
        ]),
      )),
    ),
    );
  }
}

/// 프로필에서 반복되는 표면과 여백이다.
class _Surface extends StatelessWidget {
  const _Surface({required this.child, this.radius = AppRadius.lg, this.padding = const EdgeInsets.all(20)});
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(width: double.infinity, padding: padding, decoration: BoxDecoration(color: AppTokens.surface, borderRadius: BorderRadius.circular(radius)), child: child);
}

/// 프로필 설정 목록의 한 행이다.
class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.title, this.trailing, this.onTap});
  final String title;
  final String? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(onTap: onTap, child: Container(width: double.infinity, decoration: BoxDecoration(border: title == 'Delete account' ? null : const Border(bottom: BorderSide(color: AppTokens.borderSubtle))), padding: const EdgeInsets.symmetric(vertical: AppSpacing.md), child: Row(children: [if (trailing != null) ...[Text(title, style: AppTypography.bodyLarge), const SizedBox(width: AppSpacing.sm), Expanded(child: Text(trailing!, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.bodyMedium.copyWith(color: AppTokens.textSecondary)))] else ...[Expanded(child: Text(title, style: AppTypography.bodyLarge.copyWith(color: title == 'Delete account' ? AppTokens.statusDanger : AppTokens.textPrimary))), if (title != 'Delete account') const Icon(Icons.chevron_right, size: 16, color: AppTokens.textSecondary)]])));
}

/// 프로필의 바로가기 타일이다.
class _ProfileTile extends StatelessWidget {
  const _ProfileTile({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(color: AppTokens.surface, borderRadius: BorderRadius.circular(AppRadius.lg), child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(AppRadius.lg), child: Padding(padding: const EdgeInsets.all(AppSpacing.lg), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [CircleAvatar(radius: 20, backgroundColor: title == 'Go Pro' ? AppTokens.brandLime : AppTokens.background, child: Icon(icon, color: AppTokens.textPrimary, size: 20)), const SizedBox(height: 12), Text(title, style: AppTypography.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis)]))));
}

/// 아이콘과 두 줄 설명이 있는 프로필 안내 행이다.
class _ProfileNotice extends StatelessWidget {
  const _ProfileNotice({required this.icon, required this.title, required this.subtitle, this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => _Surface(child: InkWell(onTap: onTap, child: Row(children: [CircleAvatar(radius: 20, backgroundColor: AppTokens.background, child: Icon(icon, color: AppTokens.textPrimary, size: 20)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: AppTypography.bodyLargeStrong), Text(subtitle, style: AppTypography.bodyMedium.copyWith(color: AppTokens.textSecondary))])), if (onTap != null) const Icon(Icons.chevron_right, size: 16)])));
}

/// Pro 기능 비교를 임시 데이터로 표시한다.
class _ProPage extends StatelessWidget {
  const _ProPage();
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: AppTokens.background, appBar: AppBar(backgroundColor: AppTokens.background), body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [Text('PRO', style: AppTypography.captionEyebrow.copyWith(color: AppTokens.textAccent)), const SizedBox(height: 12), Text('dadali Pro', style: AppTypography.heading1), const SizedBox(height: 12), Text('Unlock more cards and scans to track every billing cycle.', style: AppTypography.bodyLarge), const SizedBox(height: 20), _Surface(child: Column(children: [const _ComparisonRow('','Free','Pro'), const _ComparisonRow('Cards','2','Unlimited'), const _ComparisonRow('Receipt scans','10 / mo','50 / mo'), const _ComparisonRow('Scan past receipts','—','✓'), const _ComparisonRow('Calendar feed','—','✓'), const _ComparisonRow('Custom AI icons','—','✓')])), const SizedBox(height: 20), Text('\$—.99 / month · Price TBD', style: AppTypography.heading3), const SizedBox(height: 12), AppButton(label: 'Start Pro', onPressed: null), const SizedBox(height: 8), Text('Cancel anytime · Secure checkout on the web', style: AppTypography.caption.copyWith(color: AppTokens.textSecondary))])));
}

/// Pro 비교표의 세 열을 정렬한다.
class _ComparisonRow extends StatelessWidget {
  const _ComparisonRow(this.label, this.free, this.pro);
  final String label, free, pro;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 13), child: Row(children: [Expanded(flex: 2, child: Text(label, style: AppTypography.bodyLarge)), Expanded(child: Text(free, textAlign: TextAlign.center, style: AppTypography.bodyMedium)), Expanded(child: Text(pro, textAlign: TextAlign.center, style: AppTypography.bodyMediumStrong))]));
}

/// 서버 연결 전 복구 요청 입력 상태만 유지한다.
class _RecoveryPage extends StatefulWidget {
  const _RecoveryPage({this.email});
  final String? email;
  @override
  State<_RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<_RecoveryPage> {
  final Set<String> selected = {};
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: AppTokens.background, appBar: AppBar(backgroundColor: AppTokens.background, title: const Text('Recover deleted data')), body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [Text('Deleted something by mistake?', style: AppTypography.heading1), const SizedBox(height: 12), Text("Tell us what's missing and we'll try to bring it back.", style: AppTypography.bodyLarge), const SizedBox(height: 24), Text('What do you need back?', style: AppTypography.bodyLargeStrong), const SizedBox(height: 12), Wrap(spacing: 8, runSpacing: 8, children: [for (final label in ['Expenses', 'Items', 'Cards', 'Receipt images']) FilterChip(label: Text(label), selected: selected.contains(label), onSelected: (value) => setState(() { if (value) { selected.add(label); } else { selected.remove(label); } }))]), const SizedBox(height: 8), Text('Pick all that apply.', style: AppTypography.bodyMedium), const SizedBox(height: 24), Text('About when was it deleted?', style: AppTypography.bodyLargeStrong), const SizedBox(height: 12), TextField(decoration: const InputDecoration(hintText: 'Oct 24, 2026')), const SizedBox(height: 8), Text('A rough date is fine.', style: AppTypography.bodyMedium), const SizedBox(height: 24), Text('Anything else that helps?', style: AppTypography.bodyLargeStrong), const SizedBox(height: 12), const TextField(maxLines: 3, decoration: InputDecoration(hintText: 'e.g. Costco receipt from Oct 20, about \$86')), const SizedBox(height: 8), Text('Store, amount or card name.', style: AppTypography.bodyMedium), const SizedBox(height: 24), const AppButton(label: 'Send request', onPressed: null), const SizedBox(height: 12), Text("We'll reply to ${widget.email ?? 'your email'}, usually within 2 business days.", style: AppTypography.caption)])));
}
