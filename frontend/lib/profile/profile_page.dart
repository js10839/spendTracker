import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_service.dart';
import '../data/users/user_repository.dart';
import '../models/user_models.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../navigation/main_tab_navigation.dart';
import '../navigation/main_tab_switch.dart';
import '../navigation/main_tab_shell.dart';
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
  bool _deletingAccount = false;
  ReceiptQuota? _quota;
  bool _quotaLoading = true;
  String? _nickname;
  final _nicknameController = TextEditingController();
  bool _editingNickname = false;
  bool _savingNickname = false;

  @override
  void initState() {
    super.initState();
    if (widget.isMember) _loadQuota();
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  /// 현재 회원의 사용량만 조회하고 실패하면 재시도를 제공한다.
  Future<void> _loadQuota() async {
    setState(() => _quotaLoading = true);
    try {
      final repository = UserRepository.instance;
      final profile = repository is MemberProfileRepository ? await (repository as MemberProfileRepository).getProfile() : null;
      if (profile == null && repository is! ReceiptQuotaRepository) throw StateError('Receipt quota is unavailable');
      final quota = profile?.quota ?? await (repository as ReceiptQuotaRepository).getReceiptQuota();
      if (mounted) {
        setState(() {
          _quota = quota;
          _nickname = profile?.nickname;
          _quotaLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _quota = null;
          _quotaLoading = false;
        });
      }
    }
  }

  /// 현재 이름을 입력란에 채우고 같은 위치에서 수정한다.
  void _editNickname() {
    _nicknameController.text = _nickname ?? '';
    setState(() => _editingNickname = true);
  }

  /// 공백을 제외한 변경 사항을 서버에 저장하고 성공 결과만 반영한다.
  Future<void> _saveNickname(String value) async {
    if (_savingNickname) return;
    final nickname = value.trim();
    if (nickname.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a name.')));
      return;
    }
    if (nickname == (_nickname ?? '').trim()) {
      setState(() => _editingNickname = false);
      return;
    }
    setState(() => _savingNickname = true);
    try {
      final repository = UserRepository.instance;
      if (repository is! MemberProfileRepository) throw StateError('Profile is unavailable');
      final saved = await (repository as MemberProfileRepository).updateNickname(nickname);
      if (mounted) setState(() { _nickname = saved; _editingNickname = false; });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to update your name. Please try again.')));
    } finally {
      if (mounted) setState(() => _savingNickname = false);
    }
  }

  /// 회원의 알림 동의 상태에 따라 설정 시트 또는 내역을 연다.
  Future<void> _openNotifications() async {
    if (_openingNotifications) return;
    setState(() => _openingNotifications = true);
    try {
      final reminders = CardReminders.instance;
      final enabled = await reminders.isEnabled();
      if (!mounted) return;
      if (enabled) {
        _open(const _NotificationsPage());
        return;
      }
      final accepted = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: AppTokens.background,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.lg),
          ),
        ),
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Enable notifications?', style: AppTypography.heading2),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: 'Yes',
                  onPressed: () => Navigator.pop(sheetContext, true),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppButton(
                  label: 'No',
                  variant: AppButtonVariant.surface,
                  onPressed: () => Navigator.pop(sheetContext, false),
                ),
              ],
            ),
          ),
        ),
      );
      if (accepted != true || !mounted) return;
      final allowed = await reminders.enable();
      if (!mounted) return;
      if (!allowed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.md,
            ),
            content: Text('Enable notifications in your device settings.'),
          ),
        );
        return;
      }
      try {
        await reminders.sync();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              margin: EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
                vertical: AppSpacing.md,
              ),
              content: Text(
                'Unable to schedule reminders. Please try again later.',
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.md,
            ),
            content: Text('Unable to enable notifications. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _openingNotifications = false);
    }
  }

  /// 세션 종료에 성공한 경우에만 온보딩으로 이동한다.
  Future<void> _signOut() async {
    final confirmed = await _confirm(
      'Log out?',
      'Are you sure you want to log out?',
      'Log out',
    );
    if (confirmed != true || !mounted) return;
    setState(() => _signingOut = true);
    try {
      final auth = AuthService.instance;
      if (auth is! SignOutService) throw StateError('Sign out is unavailable');
      final userId = auth.currentUserId;
      await (auth as SignOutService).signOut();
      // 로그아웃 실패 시 기존 알림을 보존하고 성공 후에만 예약을 정리한다.
      if (userId != null) {
        try {
          await CardReminders.instance.clear(userId);
        } catch (_) {
          debugPrint('Unable to clear card reminders after sign out.');
        }
      }
      if (mounted) context.go('/onboarding');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.md,
            ),
            content: Text('Unable to log out. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  /// 공통 버튼을 사용해 임시 확인 대화상자를 표시한다.
  Future<bool?> _confirm(
    String title,
    String description,
    String action, {
    bool danger = false,
  }) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppTokens.background,
      title: Text(title, style: AppTypography.heading2),
      content: Text(description, style: AppTypography.bodyMedium),
      actions: [
        AppButton(
          label: action,
          variant: danger ? AppButtonVariant.danger : AppButtonVariant.primary,
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.surface,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );

  /// 삭제 확인을 받은 뒤 서버 삭제와 기기 세션 정리를 순서대로 진행한다.
  Future<void> _deleteAccount() async {
    if (_deletingAccount) return;
    var deleted = false;
    String? error;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      enableDrag: false,
      backgroundColor: AppTokens.background,
      barrierColor: AppTokens.overlayDim,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, updateSheet) => PopScope(
          canPop: !_deletingAccount && !deleted,
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xl,
                10,
                AppSpacing.xl,
                MediaQuery.paddingOf(sheetContext).bottom > 40
                    ? MediaQuery.paddingOf(sheetContext).bottom
                    : 40,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppTokens.borderSubtle,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const AppDestructiveWarningBadge(),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Delete your account?',
                    textAlign: TextAlign.center,
                    style: AppTypography.heading2,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    "This permanently deletes all your expenses, cards, categories and receipt images. This can't be undone.",
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppTokens.textSecondary,
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      error!,
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppTokens.statusDanger,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.twoXL),
                  AppButton(
                    label: deleted ? 'Try again' : 'Yes, delete everything',
                    variant: AppButtonVariant.danger,
                    labelStyle: AppButtonLabelStyle.regular,
                    onPressed: _deletingAccount
                        ? null
                        : () async {
                            updateSheet(() {
                              _deletingAccount = true;
                              error = null;
                            });
                            try {
                              final auth = AuthService.instance;
                              final userId = auth.currentUserId;
                              if (auth is! SignOutService) {
                                throw StateError('Sign out is unavailable');
                              }
                              if (!deleted) {
                                final repository = UserRepository.instance;
                                if (repository is! AccountDeletionRepository) {
                                  throw StateError(
                                    'Account deletion is unavailable',
                                  );
                                }
                                await (repository as AccountDeletionRepository)
                                    .deleteAccount();
                                deleted = true;
                              }
                              await (auth as SignOutService).signOut();
                              if (userId != null) {
                                try {
                                  await CardReminders.instance.clear(userId);
                                } catch (_) {
                                  debugPrint(
                                    'Unable to clear reminders after account deletion.',
                                  );
                                }
                              }
                              if (mounted) this.context.go('/onboarding');
                            } catch (_) {
                              if (sheetContext.mounted) {
                                updateSheet(
                                  () => error = deleted
                                      ? 'Account deleted. Please try again to sign out.'
                                      : 'Unable to delete your account. Please try again.',
                                );
                              }
                            } finally {
                              if (sheetContext.mounted) {
                                updateSheet(() => _deletingAccount = false);
                              }
                            }
                          },
                  ),
                  const SizedBox(height: 10),
                  AppButton(
                    label: 'No, keep my account',
                    variant: AppButtonVariant.white,
                    labelStyle: AppButtonLabelStyle.regular,
                    onPressed: _deletingAccount || deleted
                        ? null
                        : () => Navigator.pop(sheetContext),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 아직 준비 중인 프로필 기능은 공통 토스트로 안내한다.
  void _showComingSoon() => showComingSoonToast(context);

  /// 관련 페이지를 현재 프로필 위에 연다.
  void _open(Widget page) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      backgroundColor: AppTokens.background,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            4,
            AppSpacing.xl,
            16,
          ),
          children: [
            _header(),
            const SizedBox(height: AppSpacing.lg),
            if (widget.isMember) _scans() else _guestCard(),
            const SizedBox(height: AppSpacing.lg),
            if (!widget.isMember) ...[
              // TODO: 게스트 SQLite 보관이 완성되면 실제 저장 안내를 연결한다.
              const _ProfileNotice(
                icon: AppIconData.shieldCheck,
                title: 'Saved on this phone only',
                subtitle: 'Sign in to keep your data if you switch or lose your phone.',
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            Row(
              children: [
                if (widget.isMember) ...[
                  Expanded(
                    child: _ProfileTile(
                      icon: AppIconData.star2,
                      title: 'Go Pro',
                      onTap: _showComingSoon,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: _ProfileTile(
                    icon: AppIconData.lock,
                    title: 'Privacy',
                    onTap: _showComingSoon,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ProfileTile(
                    icon: AppIconData.document,
                    title: 'Terms',
                    onTap: _showComingSoon,
                  ),
                ),
              ],
            ),
            if (widget.isMember) ...[const SizedBox(height: 14), _account()],
          ],
        ),
      ),
      bottomNavigationBar: MainTabNavigation(
        selectedIndex: 4,
        isMember: widget.isMember,
        onSelected: (index) {
          final shell = MainTabScope.maybeOf(context);
          if (shell != null) { shell.select(index); return; }
          if (index == 0) context.pop();
          if (index == 1 || index == 3) context.pop(MainTabSwitch(index));
        },
      ),
    ),
  );

  /// 인증 여부에 따른 상단 프로필 정보를 표시한다.
  Widget _header() => Row(
    children: [
      CircleAvatar(
        radius: 26,
        backgroundColor: widget.isMember
            ? AppTokens.brandPurple
            : AppTokens.surface,
        child: widget.isMember
            ? Text(
                (_nickname?.trim().isNotEmpty ?? false) ? _nickname!.trim().characters.first.toUpperCase() : '?',
                style: AppTypography.heading3.copyWith(
                  color: AppTokens.textInverse,
                ),
              )
            : const AppIcon(
                AppIconData.userCircleSingle,
                size: 24,
                color: AppTokens.textSecondary,
              ),
      ),
      const SizedBox(width: AppSpacing.md),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: _editingNickname
                      ? AppInput(controller: _nicknameController, hintText: '이름 설정', autofocus: true, onSubmitted: _saveNickname)
                      : Text(
                          widget.isMember ? ((_nickname?.trim().isNotEmpty ?? false) ? _nickname! : '이름 설정') : 'Guest',
                          style: AppTypography.heading3,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                if (widget.isMember) ...[
                  const SizedBox(width: AppSpacing.sm),
                  InkWell(
                    key: const Key('profile-nickname-action'),
                    onTap: _savingNickname ? null : (_editingNickname ? () => _saveNickname(_nicknameController.text) : _editNickname),
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: AppTokens.surface,
                      child: AppIcon(
                        _editingNickname ? AppIconData.check : AppIconData.pencilChubby,
                        size: 16,
                        color: AppTokens.textPrimary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (widget.isMember)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: AppTokens.surface,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Text.rich(
                  TextSpan(
                    style: AppTypography.caption,
                    children: [
                      const TextSpan(text: 'Free plan'),
                      TextSpan(
                        text: ' · USD',
                        style: TextStyle(color: AppTokens.textSecondary),
                      ),
                    ],
                  ),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: AppTokens.surface,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppPalette.accentOrange,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text('Not signed in', style: AppTypography.caption),
                  ],
                ),
              ),
          ],
        ),
      ),
      if (widget.isMember)
        IconButton(
          onPressed: !_openingNotifications ? _openNotifications : null,
          style: IconButton.styleFrom(
            backgroundColor: AppTokens.surface,
            fixedSize: const Size(44, 44),
          ),
          tooltip: 'Notifications',
          icon: const AppIcon(AppIconData.ringingBellNotification, size: 20),
        ),
    ],
  );

  /// 조회 중에도 사용량 카드의 배치를 유지한다.
  Widget _scans() {
    final quota = _quota;
    final loading = quota == null;
    if (loading && !_quotaLoading) {
      return _Surface(
        radius: AppRadius.xl,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Unable to load receipt scans.',
              style: AppTypography.bodyMedium,
            ),
            TextButton(onPressed: _loadQuota, child: const Text('Try again')),
          ],
        ),
      );
    }
    final resetLabel = Text(
      loading ? 'Resets Sep 30 · no rollover' : _receiptResetLabel(quota.resetsAt),
      style: AppTypography.caption,
    );
    final progress = loading || quota.limit <= 0
        ? 0.0
        : (quota.remaining / quota.limit).clamp(0.0, 1.0);
    return _Surface(
      radius: AppRadius.xl,
      child: Semantics(
        key: const Key('profile-receipt-quota'),
        label: loading ? 'Loading receipt scans' : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Receipt scans left',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppTokens.textPrimary.withValues(alpha: .70),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: loading ? AppTokens.borderSubtle : AppTokens.background,
                      borderRadius: BorderRadius.circular(AppRadius.full),
                    ),
                    child: loading
                        ? Visibility(visible: false, maintainSize: true, maintainAnimation: true, maintainState: true, child: resetLabel)
                        : resetLabel,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                _scanCount(loading ? null : '${quota.remaining}', '00', AppTypography.displayLarge),
                const SizedBox(width: 6),
                _scanCount(
                  loading ? null : '/ ${quota.limit}',
                  '/ 00',
                  AppTypography.heading2.copyWith(
                    color: AppTokens.textPrimary.withValues(alpha: .55),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.xs),
              child: loading
                  ? const SizedBox(width: double.infinity, height: AppSpacing.sm, child: ColoredBox(color: AppTokens.borderSubtle))
                  : LinearProgressIndicator(
                      value: progress,
                      minHeight: AppSpacing.sm,
                      backgroundColor: AppTokens.background,
                      valueColor: const AlwaysStoppedAnimation(AppTokens.brandPurple),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// 초기화 시각을 기기 날짜로 바꿔 표시한다.
  String _receiptResetLabel(DateTime resetsAt) {
    final local = resetsAt.toLocal();
    final month = const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][local.month - 1];
    return 'Resets $month ${local.day} · no rollover';
  }

  /// 숫자를 받기 전에는 같은 글꼴의 높이와 기준선으로 자리만 잡는다.
  Widget _scanCount(String? value, String placeholder, TextStyle style) {
    if (value != null) return Text(value, style: style);
    return DecoratedBox(
      decoration: BoxDecoration(color: AppTokens.borderSubtle, borderRadius: BorderRadius.circular(AppRadius.sm)),
      child: ExcludeSemantics(child: Text(placeholder, style: style.copyWith(color: Colors.transparent))),
    );
  }

  /// 게스트의 임시 가입 안내를 표시한다.
  Widget _guestCard() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.xl),
    decoration: BoxDecoration(
      color: AppTokens.brandLime,
      borderRadius: BorderRadius.circular(AppRadius.xl),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FREE TO JOIN',
          style: AppTypography.captionEyebrow.copyWith(
            color: AppTokens.textPrimary.withValues(alpha: .60),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('Create your account', style: AppTypography.heading1),
        const SizedBox(height: AppSpacing.lg),
        for (final label in [
          'Back up your cards, calendar & receipts',
          'Pick up where you left off on any device',
          '15 free AI receipt scans every month',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 11,
                  backgroundColor: AppTokens.textPrimary,
                  child: AppIcon(
                    AppIconData.check,
                    size: 16,
                    color: AppTokens.background,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(label, style: AppTypography.bodyMedium)),
              ],
            ),
          ),
        const SizedBox(height: 6),
        AppButton(
          label: 'Create account',
          variant: AppButtonVariant.white,
          labelStyle: AppButtonLabelStyle.regular,
          onPressed: () => context.push('/login'),
        ),
        const SizedBox(height: AppSpacing.lg),
        Center(
          child: InkWell(
            onTap: () => context.push('/login'),
            child: Text.rich(
              TextSpan(
                style: AppTypography.bodyMedium,
                children: [
                  TextSpan(
                    text: 'Already have an account? ',
                    style: TextStyle(
                      color: AppTokens.textPrimary.withValues(alpha: .6),
                    ),
                  ),
                  TextSpan(
                    text: 'Log in',
                    style: AppTypography.bodyMediumStrong,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  /// 계정 작업을 목록으로 표시한다.
  Widget _account() => _Surface(
    padding: const EdgeInsets.only(
      top: AppSpacing.lg,
      left: AppSpacing.xl,
      right: AppSpacing.xl,
      bottom: 6,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ACCOUNT',
          style: AppTypography.captionEyebrow.copyWith(
            color: AppTokens.textAccent,
          ),
        ),
        _ProfileRow(
          title: 'Email',
          trailing: AuthService.instance.currentEmail ?? '',
          onTap: null,
        ),
        _ProfileRow(
          title: 'Recover a deleted transaction',
          onTap: _showComingSoon,
        ),
        _ProfileRow(title: 'Log out', onTap: _signingOut ? null : _signOut),
        _ProfileRow(title: 'Delete account', onTap: _deleteAccount),
      ],
    ),
  );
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

/// 프로필에서 반복되는 표면과 여백이다.
class _Surface extends StatelessWidget {
  const _Surface({
    required this.child,
    this.radius = AppRadius.lg,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: AppTokens.surface,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: child,
  );
}

/// 프로필 설정 목록의 한 행이다.
class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.title, this.trailing, this.onTap});
  final String title;
  final String? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: title == 'Delete account'
            ? null
            : const Border(bottom: BorderSide(color: AppTokens.borderSubtle)),
      ),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          if (trailing != null) ...[
            Text(title, style: AppTypography.bodyLarge),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                trailing!,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppTokens.textSecondary,
                ),
              ),
            ),
          ] else ...[
            Expanded(
              child: Text(
                title,
                style: AppTypography.bodyLarge.copyWith(
                  color: title == 'Delete account'
                      ? AppTokens.statusDanger
                      : AppTokens.textPrimary,
                ),
              ),
            ),
            if (title != 'Delete account')
              const AppIcon(
                AppIconData.chevronRight,
                size: 16,
                color: AppTokens.textSecondary,
              ),
          ],
        ],
      ),
    ),
  );
}

/// 프로필의 바로가기 타일이다.
class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });
  final AppIconData icon;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: AppTokens.surface,
    borderRadius: BorderRadius.circular(AppRadius.lg),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: title == 'Go Pro'
                  ? AppTokens.brandLime
                  : AppTokens.background,
              child: AppIcon(icon, color: AppTokens.textPrimary, size: 20),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: AppTypography.bodyLarge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    ),
  );
}

/// 아이콘과 두 줄 설명이 있는 프로필 안내 행이다.
class _ProfileNotice extends StatelessWidget {
  const _ProfileNotice({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final AppIconData icon;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => _Surface(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: AppTokens.background,
          child: AppIcon(icon, color: AppTokens.textPrimary, size: 20),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTypography.bodyLarge),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppTokens.textBody,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
