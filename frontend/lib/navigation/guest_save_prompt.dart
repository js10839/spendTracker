import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../design_system/components.dart';

/// 게스트 저장소가 연결될 때까지 입력 전에 가입 경로를 안내한다.
Future<void> showGuestSavePrompt(BuildContext context) async {
  final createAccount = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AppMessageDialog(
      title: 'Create an account to save',
      description: 'Sign up or log in to save expenses, cards and income.',
      actions: [
        AppButton(
          label: 'Continue',
          onPressed: () => Navigator.pop(dialogContext, true),
        ),
        AppButton(
          label: 'Not now',
          variant: AppButtonVariant.surface,
          onPressed: () => Navigator.pop(dialogContext, false),
        ),
      ],
    ),
  );
  if (createAccount == true && context.mounted) {
    await context.push<void>('/login');
  }
}
