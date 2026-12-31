// KO: 이메일 입력을 검증하고 OTP를 요청한 뒤 코드 화면을 열며, 뒤로 돌아올 때 입력한 주소를 유지한다. | EN: Validates the email address, requests an OTP, and opens code entry while keeping the address on return.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import 'auth_service.dart';

/// 이메일을 입력받아 로그인 또는 가입 인증 코드를 요청한다.
class LoginEmailPage extends StatefulWidget {
  const LoginEmailPage({super.key});

  @override
  State<LoginEmailPage> createState() => _LoginEmailPageState();
}

class _LoginEmailPageState extends State<LoginEmailPage> {
  final _email = TextEditingController();
  bool _loading = false;
  String? _error;

  /// 이메일 형식을 확인하고 인증 코드를 전송한다.
  Future<void> _send() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      setState(() => _error = 'Please enter a valid email address.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AuthService.instance.sendCode(email);
      if (mounted) context.pushNamed('login-code', extra: email);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unable to send a code. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTokens.background,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: constraints.maxWidth,
              minHeight: constraints.maxHeight,
            ),
            child: IntrinsicHeight(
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
                    Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: AppSpacing.xs), child: AppBackButton(onPressed: () {
                      if (context.canPop()) { context.pop(); } else { context.goNamed('onboarding'); }
                    }))),
                    const SizedBox(height: AppSpacing.fourXL),
                    Text(
                      'What’s your email',
                      textAlign: TextAlign.center,
                      style: AppTypography.displayNumber,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Track every card by its statement cycle.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyLarge.copyWith(
                        color: AppTokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppInput(
                      key: const Key('login-email'),
                      controller: _email,
                      hintText: 'Your email',
                      keyboardType: TextInputType.emailAddress,
                      inputStyle: AppInputStyle.onboardingEmail,
                      hasError: _error != null,
                      onChanged: (_) => setState(() => _error = null),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                      child: Text(
                        _error ?? 'We’ll send you a confirmation email.',
                        style: AppTypography.bodyMedium.copyWith(
                          color: _error == null
                              ? AppTokens.textSecondary
                              : AppTokens.statusDanger,
                        ),
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(height: AppSpacing.twoXL),
                    AppButton(
                      label: 'Continue',
                      onPressed: !_loading && _email.text.trim().isNotEmpty
                          ? _send
                          : null,
                      variant: _loading || _email.text.trim().isEmpty
                          ? AppButtonVariant.disabled
                          : AppButtonVariant.primary,
                      disabledBackgroundColor: AppTokens.surface,
                      disabledForegroundColor: AppTokens.textSecondary,
                      labelStyle: AppButtonLabelStyle.regular,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    const SizedBox(height: 21),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
