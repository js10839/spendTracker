// KO: 라이브 카메라 화면에 영수증 프레임을 겹치고, 사용 불가 시 설정으로 이동하는 안내를 표시한다. | EN: Displays the live camera feed with a receipt frame and a settings prompt when the camera is unavailable.

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';

/// 영역 안에서 라이브 화면을 비율에 맞춰 채우고 가이드를 그 위에 표시한다.
class ReceiptCameraPreview extends StatelessWidget {
  const ReceiptCameraPreview({
    super.key,
    required this.camera,
    required this.error,
    required this.onOpenSettings,
  });

  final CameraController? camera;
  final String? error;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final controller = camera;
    if (error != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.sm,
            children: [
              Text(
                error!,
                textAlign: TextAlign.center,
                style: AppTypography.bodyLarge.copyWith(
                  color: AppTokens.textInverse,
                ),
              ),
              TextButton(
                onPressed: onOpenSettings,
                style: TextButton.styleFrom(
                  foregroundColor: AppTokens.brandLime,
                ),
                child: const Text('Open Settings'),
              ),
            ],
          ),
        ),
      );
    }
    if (controller == null) return const SizedBox.expand();
    final size = controller.value.previewSize!;
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          bottom: AppSpacing.fourXL + AppSpacing.twoXL,
          child: TweenAnimationBuilder<double>(
            key: ObjectKey(controller),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            builder: (_, opacity, child) =>
                Opacity(opacity: opacity, child: child),
            child: ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox.fromSize(
                  size: portrait ? size.flipped : size,
                  child: CameraPreview(controller),
                ),
              ),
            ),
          ),
        ),
        IgnorePointer(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: 56,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 290,
                  maxHeight: 460,
                ),
                child: AspectRatio(
                  aspectRatio: 290 / 460,
                  child: Stack(
                    children: [
                      Align(
                        alignment: Alignment.topLeft,
                        child: receiptCameraAsset('corner'),
                      ),
                      Align(
                        alignment: Alignment.topRight,
                        child: receiptCameraAsset('corner1'),
                      ),
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: receiptCameraAsset('corner2'),
                      ),
                      Align(
                        alignment: Alignment.bottomRight,
                        child: receiptCameraAsset('corner3'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              0,
              AppSpacing.xl,
              AppSpacing.fourXL,
            ),
            child: Text(
              'Fit the whole receipt in the frame',
              textAlign: TextAlign.center,
              style: AppTypography.bodyMediumStrong.copyWith(
                color: AppTokens.textInverse,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// SVG의 원본 크기를 유지하고 접근성 이름은 버튼에 부여한다.
Widget receiptCameraAsset(String part) => SvgPicture.asset(
  'assets/home/receipt_camera_$part.svg',
  excludeFromSemantics: true,
);
