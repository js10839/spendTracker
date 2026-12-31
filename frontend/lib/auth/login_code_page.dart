// KO: 이메일 OTP 입력·재발송·검증을 처리하고, 회원 초기화 결과에 따라 홈이나 가입 화면으로 이동한다. | EN: Handles email OTP entry, resend, and verification, then routes to Home or signup based on member bootstrap.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import '../data/users/user_repository.dart';
import '../core/api_client.dart';
import '../onboarding/onboarding_motion.dart';
import 'auth_service.dart';
import 'member_bootstrap.dart';

/// 로그인 또는 가입을 위한 이메일 OTP를 확인한다.
class LoginCodePage extends StatefulWidget {
  const LoginCodePage({super.key, required this.email});
  final String email;

  @override
  State<LoginCodePage> createState() => _LoginCodePageState();
}

class _LoginCodePageState extends State<LoginCodePage> with SingleTickerProviderStateMixin {
  final _code = TextEditingController();
  final _focus = FocusNode();
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
  Timer? _timer;
  int _remaining = 60;
  bool _loading = false;
  bool _verifying = false;
  String? _message;
  bool _error = false;
  bool _invalidCode = false;
  bool _verified = false;
  late final TapGestureRecognizer _changeEmail = TapGestureRecognizer()..onTap = _backToEmail;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    _startCooldown();
  }

  /// 포커스에 맞춰 현재 인증번호 칸을 갱신한다.
  void _focusChanged() => setState(() {});

  /// 인증과 회원 판별이 진행 중이면 이메일 화면으로 돌아가지 않는다.
  void _backToEmail() {
    if (_verifying) return;
    if (context.canPop()) { context.pop(); } else { context.goNamed('login-email'); }
  }

  /// 서버의 기본 발송 간격 동안 재요청을 막는다.
  void _startCooldown() {
    _timer?.cancel();
    _remaining = 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _remaining--);
      if (_remaining == 0) timer.cancel();
    });
  }

  /// 여섯 자리가 입력되면 Supabase에 코드를 검증한다.
  Future<void> _verify(String code) async {
    if (code.length != 6 || _loading) return;
    setState(() {
      _loading = true;
      _verifying = true;
      _message = null;
      _error = false;
      _invalidCode = false;
    });
    try {
      await AuthService.instance.verifyCode(widget.email, code);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _invalidCode = error is InvalidOtpException;
        _message = _invalidCode
            ? "That code doesn't match. Try again."
            : 'Unable to verify the code. Please try again.';
        _error = true;
        _loading = false;
        _verifying = false;
      });
      if (_invalidCode) {
        unawaited(HapticFeedback.vibrate());
        if (!MediaQuery.disableAnimationsOf(context)) _shake.forward(from: 0);
      }
      return;
    }
    if (!mounted) return;
    setState(() => _verified = true);
    await _bootstrap();
  }

  /// 인증이 완료된 세션으로 앱 데이터를 초기화하고 실패 시 재시도한다.
  Future<void> _bootstrap() async {
    setState(() { _loading = true; _verifying = true; _message = null; _error = false; });
    try {
      final access = await MemberBootstrap(AuthService.instance, UserRepository.instance).run();
      if (!mounted) return;
      if (access == null) {
        context.goNamed('login-email');
      } else if (access.onboardingRequired) {
        context.goNamed('signup', extra: access);
      } else {
        context.goNamed('home', extra: OnboardingHomeTransition(access));
      }
    } catch (error) {
      // 인증 정보와 응답 본문 없이 디버그 환경에서 실패 유형만 확인한다.
      if (kDebugMode) debugPrint(error is ApiException ? 'Bootstrap failed: HTTP ${error.statusCode}' : 'Bootstrap failed: ${error.runtimeType}');
      if (mounted) setState(() { _message = 'Unable to set up your account. Please try again.'; _error = true; });
    } finally {
      if (mounted) setState(() { _loading = false; _verifying = false; });
    }
  }

  /// 같은 이메일로 인증 코드를 다시 요청한다.
  Future<void> _resend() async {
    if (_loading || _remaining > 0) return;
    setState(() {
      _loading = true;
      _message = null;
      _error = false;
      _invalidCode = false;
    });
    try {
      await AuthService.instance.sendCode(widget.email);
      if (!mounted) return;
      setState(() {
        _startCooldown();
        _message = 'A new code has been sent.';
        _code.clear();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'Unable to send a code. Please try again.';
          _error = true;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 기기에 설치된 이메일 앱을 열거나 사용할 수 없음을 알린다.
  Future<void> _openEmail() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: AnimationStyle(duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300), reverseDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 300), curve: Curves.easeOut, reverseCurve: Curves.easeOut),
      backgroundColor: AppTokens.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl))),
      builder: (sheetContext) => SafeArea(child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Open email app', style: AppTypography.heading2),
          const SizedBox(height: AppSpacing.lg),
          for (final label in ['Gmail', 'Mail']) ListTile(contentPadding: EdgeInsets.zero, horizontalTitleGap: AppSpacing.md, leading: Container(width: 40, height: 40, alignment: Alignment.center, decoration: const BoxDecoration(color: AppTokens.surface, shape: BoxShape.circle), child: SvgPicture.asset(label == 'Gmail' ? 'assets/icons/gmail.svg' : 'assets/icons/mail_send.svg', width: 20, height: 20)), title: Text(label, style: AppTypography.bodyLargeStrong), trailing: const Icon(Icons.chevron_right, color: AppTokens.textSecondary), onTap: () => Navigator.pop(sheetContext, label)),
          const SizedBox(height: AppSpacing.lg),
          AppButton(label: 'Cancel', variant: AppButtonVariant.surface, onPressed: () => Navigator.pop(sheetContext)),
        ]),
      )),
    );
    if (chosen == null || !mounted) return;
    try {
      final platform = Theme.of(context).platform;
      final opened = platform == TargetPlatform.android
          ? await const MethodChannel('dadali/email_app').invokeMethod<bool>(chosen == 'Gmail' ? 'openGmail' : 'open') ?? false
          : platform == TargetPlatform.iOS && await launchUrl(Uri.parse(chosen == 'Gmail' ? 'googlegmail://' : 'message://'), mode: LaunchMode.externalApplication);
      if (opened || !mounted) return;
    } catch (_) {
      if (!mounted) return;
    }
    if (mounted) {
      setState(() {
        _message = 'Unable to open the email app. Please open it manually.';
        _error = true;
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _shake.dispose();
    _changeEmail.dispose();
    _code.dispose();
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(canPop: !_verifying, child: Scaffold(
    backgroundColor: AppTokens.background,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: constraints.maxWidth,
              minHeight: constraints.maxHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.sm,
                AppSpacing.xl,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(padding: const EdgeInsets.only(left: AppSpacing.xs), child: AppBackButton(onPressed: _verifying ? null : _backToEmail)),
                  ),
                  const SizedBox(height: AppSpacing.fourXL),
                  Text(
                    'Check your inbox',
                    textAlign: TextAlign.center,
                    style: AppTypography.displayNumber,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text.rich(TextSpan(style: AppTypography.bodyLarge.copyWith(color: AppTokens.textSecondary), children: [
                    const TextSpan(text: 'We sent a 6-digit code to '),
                    TextSpan(text: widget.email, style: AppTypography.bodyLarge.copyWith(color: AppTokens.textPrimary, fontWeight: FontWeight.w500)),
                    const TextSpan(text: '.'),
                  ]), textAlign: TextAlign.center),
                  const SizedBox(height: AppSpacing.lg),
                  AnimatedBuilder(animation: _shake, builder: (context, child) => Transform.translate(
                    offset: Offset(math.sin(_shake.value * math.pi * 6) * 8 * (1 - _shake.value), 0),
                    child: child,
                  ), child: AppCodeVerificationScan(verifying: _verifying, child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Row(
                        children: [
                          for (var i = 0; i < 6; i++) ...[
                            if (i > 0) const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: AppCodeDigit(
                                  state: _invalidCode ? AppCodeDigitState.invalid : i < _code.text.length
                                      ? AppCodeDigitState.filled
                                      : i == _code.text.length &&
                                            _focus.hasFocus
                                      ? AppCodeDigitState.active
                                      : AppCodeDigitState.empty,
                                  digit: i < _code.text.length
                                      ? _code.text[i]
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Positioned.fill(
                        child: Opacity(
                          opacity: 0.01,
                          child: TextField(
                            key: const Key('login-code'),
                            controller: _code,
                            focusNode: _focus,
                            autofocus: true,
                            readOnly: _loading || _verified,
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            onChanged: (value) {
                              if (_shake.isAnimating) _shake.reset();
                              setState(() {
                                _message = null;
                                _error = false;
                                _invalidCode = false;
                              });
                              if (value.length == 6) _verify(value);
                            },
                          ),
                        ),
                      ),
                    ],
                  ))),
                  const SizedBox(height: AppSpacing.lg),
                  if (_message != null) ...[
                    Text(
                      _message!,
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMedium.copyWith(
                        color: _error
                            ? AppTokens.statusDanger
                            : AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (_verified && _error) ...[
                    AppButton(label: 'Try again', onPressed: _loading ? null : _bootstrap),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  Text.rich(TextSpan(style: AppTypography.bodyMedium.copyWith(color: AppTokens.textSecondary), children: [
                    const TextSpan(text: 'Didn’t get it? Check your spam folder or '),
                    TextSpan(text: 'use another email', recognizer: _verifying ? null : _changeEmail, style: AppTypography.bodyMedium.copyWith(color: _verifying ? AppTokens.textDisabled : AppTokens.brandPurple, fontWeight: FontWeight.w500, decoration: TextDecoration.underline)),
                    const TextSpan(text: '.'),
                  ]), textAlign: TextAlign.center),
                  const SizedBox(height: AppSpacing.lg),
                  AppButton(label: 'Open email app', onPressed: _openEmail),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    label: _remaining > 0
                        ? 'Resend code ($_remaining s)'
                        : 'Resend code',
                    onPressed: !_verified && !_loading && _remaining == 0 ? _resend : null,
                    variant: !_verified && !_loading && _remaining == 0
                        ? AppButtonVariant.outline
                        : AppButtonVariant.disabled,
                    disabledBackgroundColor: AppTokens.surface,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  ));
}
