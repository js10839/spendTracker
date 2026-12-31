// KO: 회원·게스트 프로필을 조립하고 닉네임, 영수증 사용량, 알림 진입, 로그아웃 및 계정 삭제를 연결한다. | EN: Coordinates member and guest profiles, nickname edits, scan quota, notifications, sign-out, and account deletion.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_service.dart';
import '../data/users/user_repository.dart';
import '../models/user_models.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../navigation/main_tab_navigation.dart';
import '../navigation/main_tab_switch.dart';
import '../navigation/main_tab_shell.dart';
import '../notifications/card_reminders.dart';
import 'profile_notifications_page.dart';
import 'widgets/profile_account_deletion_sheet.dart';
import 'widgets/profile_account_section.dart';
import 'widgets/profile_components.dart';
import 'widgets/profile_confirmations.dart';
import 'widgets/profile_guest_card.dart';
import 'widgets/profile_header.dart';
import 'widgets/profile_receipt_quota_card.dart';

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
  bool _showingDeleteSheet = false;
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
        _open(const ProfileNotificationsPage());
        return;
      }
      final accepted = await showProfileNotificationConsent(context);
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
    final confirmed = await showProfileLogoutConfirmation(context);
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

  /// 삭제 시트를 한 번 열고 계정 정리가 끝나면 온보딩으로 이동한다.
  Future<void> _deleteAccount() async {
    if (_showingDeleteSheet) return;
    _showingDeleteSheet = true;
    try {
      await showProfileAccountDeletionSheet(
        context,
        onDeleted: () {
          if (mounted) context.go('/onboarding');
        },
      );
    } finally {
      _showingDeleteSheet = false;
    }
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
            ProfileHeader(
              isMember: widget.isMember,
              nickname: _nickname,
              nicknameController: _nicknameController,
              editingNickname: _editingNickname,
              savingNickname: _savingNickname,
              onEditNickname: _editNickname,
              onSaveNickname: _saveNickname,
              onOpenNotifications: _openingNotifications ? null : _openNotifications,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (widget.isMember)
              ProfileReceiptQuotaCard(
                quota: _quota,
                isLoading: _quotaLoading,
                onRetry: _loadQuota,
              )
            else
              ProfileGuestCard(onLogIn: () => context.push('/login')),
            const SizedBox(height: AppSpacing.lg),
            if (!widget.isMember) ...[
              // TODO: 게스트 SQLite 보관이 완성되면 실제 저장 안내를 연결한다.
              const ProfileNotice(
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
                    child: ProfileTile(
                      icon: AppIconData.star2,
                      title: 'Go Pro',
                      onTap: _showComingSoon,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: ProfileTile(
                    icon: AppIconData.lock,
                    title: 'Privacy',
                    onTap: _showComingSoon,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ProfileTile(
                    icon: AppIconData.document,
                    title: 'Terms',
                    onTap: _showComingSoon,
                  ),
                ),
              ],
            ),
            if (widget.isMember) ...[
              const SizedBox(height: 14),
              ProfileAccountSection(
                email: AuthService.instance.currentEmail ?? '',
                onRecover: _showComingSoon,
                onSignOut: _signingOut ? null : _signOut,
                onDeleteAccount: _deleteAccount,
              ),
            ],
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
}
