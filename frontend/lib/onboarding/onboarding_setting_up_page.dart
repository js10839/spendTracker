// KO: 회원 카드 설정을 저장하고 실패한 카드만 재시도하며 저장과 로딩 애니메이션이 끝나면 완료 화면을 연다. | EN: Saves member card settings, retries cards not yet saved, and advances after saving and the setup animation are complete.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_service.dart';
import '../data/payment_methods/payment_method_repository.dart';
import '../design_system/components.dart';
import '../design_system/tokens.dart';
import '../design_system/typography.dart';
import 'closing_cycle.dart';
import 'onboarding_card_color.dart';
import 'onboarding_summary.dart';
import 'widgets/onboarding_animation.dart';
import '../notifications/card_reminders.dart';

/// 설정 저장과 애니메이션이 완료되면 다음 화면으로 이동한다.
class OnboardingSettingUpPage extends StatefulWidget {
  const OnboardingSettingUpPage({super.key, required this.summary});
  final OnboardingSummary summary;

  @override
  State<OnboardingSettingUpPage> createState() => _OnboardingSettingUpPageState();
}

class _OnboardingSettingUpPageState extends State<OnboardingSettingUpPage> {
  final _saved = <String>{};
  bool _saving = false;
  bool _failed = false;
  bool _finishedSaving = false;
  bool _finishedAnimation = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _finishedAnimation = widget.summary.cards.isEmpty;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _saveCards();
    });
  }

  /// 현재 화면에서 저장에 성공한 카드는 재요청하지 않는다.
  Future<void> _saveCards() async {
    if (_saving) return;
    setState(() { _saving = true; _failed = false; });
    try {
      final auth = AuthService.instance;
      final userId = auth.currentUserId;
      // TODO: 게스트 카드 설정은 로컬 SQLite 저장소가 연결되면 저장한다.
      if (userId != null && widget.summary.cards.isNotEmpty) {
        if (!await auth.hasUsableSession() || auth.currentUserId != userId) throw StateError('Session unavailable');
        for (final card in widget.summary.cards.entries) {
          if (_saved.contains(card.key)) continue;
          if (auth.currentUserId != userId) throw StateError('Session changed');
          // TODO: 앱 종료나 응답 유실 후 중복 방지는 백엔드와 함께 지원한다.
          await PaymentMethodRepository.instance.createCreditCard(name: card.key, closingDay: card.value, color: onboardingCardColor(card.key));
          if (!mounted) return;
          setState(() => _saved.add(card.key));
        }
      }
      if (mounted) setState(() => _finishedSaving = true);
      // 저장이 끝난 카드만 알림 예약에 반영한다. 조회가 실패해도 온보딩은 계속된다.
      // TODO: 첫 예약 실패를 사용자에게 안내할 디자인과 재시도 동작을 정한다.
      unawaited(CardReminders.instance.sync().catchError((Object _) {}));
      _navigateWhenReady();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 카드가 있으면 GIF 한 사이클과 저장을 기다린 뒤 이동한다.
  void _navigateWhenReady() {
    if (!mounted || !_finishedSaving || !_finishedAnimation || _navigated) return;
    _navigated = true;
    context.goNamed('onboarding-ready');
  }

  /// 애니메이션 완료를 기록하고 저장 완료 여부를 확인한다.
  void _onAnimationComplete() {
    _finishedAnimation = true;
    _navigateWhenReady();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTokens.background,
    body: SafeArea(child: LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(constraints: BoxConstraints(minHeight: constraints.maxHeight), child: IntrinsicHeight(
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.sm), child: Column(children: [
          const Spacer(),
          // 원본 GIF의 800×1040 캔버스에서 로딩 원만 120×120으로 보여준다.
          SizedBox(width: 120, height: 120, child: Stack(clipBehavior: Clip.hardEdge, children: [
            Positioned(left: -122, top: -118, width: 364, height: 473, child: OnboardingAnimation(asset: 'assets/onboarding/setup.gif', width: 364, height: 473, lastFrame: 119, onComplete: _onAnimationComplete)),
          ])),
          const SizedBox(height: AppSpacing.twoXL),
          Text('Setting up your card calendar…', textAlign: TextAlign.center, style: AppTypography.displayNumber),
          const SizedBox(height: AppSpacing.twoXL),
          Container(width: double.infinity, padding: const EdgeInsets.all(AppSpacing.xl), decoration: BoxDecoration(color: AppTokens.background, borderRadius: BorderRadius.circular(AppRadius.lg)), child: Column(children: [
            for (final card in widget.summary.cards.entries) ...[
              if (card.key != widget.summary.cards.keys.first) const SizedBox(height: AppSpacing.lg),
              Row(children: [
                Container(width: 24, height: 24, decoration: BoxDecoration(shape: BoxShape.circle, color: _saved.contains(card.key) ? AppTokens.brandLime : AppTokens.background, border: _saved.contains(card.key) ? null : Border.all(color: AppTokens.borderStrong, width: 1.5)), child: _saved.contains(card.key) ? const Icon(Icons.check, size: 16, color: AppTokens.textPrimary) : null),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Text('${card.key} · closes on the ${ordinalDay(card.value)}', style: AppTypography.bodyLarge)),
              ]),
            ],
          ])),
          if (_failed) Padding(padding: const EdgeInsets.all(AppSpacing.lg), child: Column(children: [
            // TODO: 저장 오류 화면은 확정된 디자인으로 교체한다.
            Text('Unable to save your cards. Please try again.', textAlign: TextAlign.center, style: AppTypography.bodyMedium.copyWith(color: AppTokens.statusDanger)),
            const SizedBox(height: AppSpacing.sm),
            AppButton(label: 'Try again', onPressed: _saving ? null : _saveCards),
          ])),
          const Spacer(),
        ])),
      )),
    ))),
  );
}
