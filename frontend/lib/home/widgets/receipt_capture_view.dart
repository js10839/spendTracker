// KO: 영수증 촬영용 카메라 생명주기와 플래시·셔터·갤러리 동작, 스캔 잔여량에 따른 입력 제한을 관리한다. | EN: Manages the receipt camera lifecycle, flash, shutter, and gallery and applies controls based on the remaining scan quota.

import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;

import '../../design_system/components.dart';
import '../../design_system/tokens.dart';
import '../../design_system/typography.dart';
import 'receipt_camera_preview.dart';

/// 촬영과 시스템 사진 선택기에서 얻은 이미지를 스캔 화면에 전달한다.
class ReceiptCaptureView extends StatefulWidget {
  const ReceiptCaptureView({
    super.key,
    required this.onImage,
    this.remaining,
    this.pickImage,
    this.createCamera,
  });

  final Future<void> Function(XFile) onImage;
  final int? remaining;
  final Future<XFile?> Function()? pickImage;
  final Future<CameraController> Function()? createCamera;

  @override
  State<ReceiptCaptureView> createState() => _ReceiptCaptureViewState();
}

class _ReceiptCaptureViewState extends State<ReceiptCaptureView>
    with WidgetsBindingObserver {
  static const _settings = MethodChannel('dadali/app_settings');
  CameraController? _camera;
  Future<void> _cameraUpdate = Future.value();
  String? _cameraError;
  bool _foreground = true;
  bool _acquiring = false;
  bool _galleryOpen = false;
  bool _torch = false;
  bool _changingFlash = false;

  bool get _needsCamera => mounted && _foreground && !_galleryOpen;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_syncCamera());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground && !_galleryOpen) _cameraError = null;
    unawaited(_syncCamera());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _foreground = false;
    unawaited(_syncCamera());
    super.dispose();
  }

  /// 후면 카메라를 사진 모드로 열고 오디오 입력은 요청하지 않는다.
  Future<CameraController> _createRearCamera() async {
    final cameras = await availableCameras();
    final rear = cameras
        .where((camera) => camera.lensDirection == CameraLensDirection.back)
        .firstOrNull;
    if (rear == null) {
      throw CameraException('NoRearCamera', 'Rear camera unavailable');
    }
    return CameraController(rear, ResolutionPreset.high, enableAudio: false);
  }

  /// 초기화와 해제를 직렬화해 사진 선택기와 앱 복귀가 겹쳐도 컨트롤러를 하나만 연다.
  Future<void> _syncCamera() => _cameraUpdate = _cameraUpdate.then((_) async {
    if (!_needsCamera) {
      final camera = _camera;
      if (camera == null) return;
      _camera = null;
      if (mounted) setState(() {});
      await _disposeCamera(camera);
      return;
    }
    if (_camera != null || _cameraError != null) return;
    CameraController? camera;
    try {
      camera = await (widget.createCamera ?? _createRearCamera)();
      if (_needsCamera) await camera.initialize();
      if (!_needsCamera) {
        await _disposeCamera(camera);
        return;
      }
      setState(() {
        _camera = camera;
        _torch = false;
      });
    } catch (error) {
      if (camera != null) await _disposeCamera(camera);
      if (!_needsCamera) return;
      setState(() {
        _cameraError = switch (error) {
          CameraException(
            code: 'CameraAccessDenied' ||
                'CameraAccessDeniedWithoutPrompt' ||
                'CameraAccessRestricted',
          ) =>
            'Allow camera access in Settings to scan a receipt.',
          _ =>
            'Unable to start the camera. Check camera access in Settings or choose a photo.',
        };
      });
    }
  });

  /// 네이티브 카메라가 이미 해제됐더라도 이후 초기화는 계속할 수 있게 한다.
  Future<void> _disposeCamera(CameraController camera) async {
    try {
      await camera.dispose();
    } catch (_) {
      // 일부 기기는 앱이 비활성화될 때 먼저 카메라 연결을 끊는다.
    }
  }

  /// 촬영·갤러리 입력을 직렬화하고 취소하면 카메라로 돌아간다.
  Future<void> _acquireImage({CameraController? camera}) async {
    if (_acquiring ||
        _changingFlash ||
        widget.remaining == 0 ||
        (camera != null && _camera != camera)) {
      return;
    }
    final fromGallery = camera == null;
    setState(() {
      _acquiring = true;
      _galleryOpen = fromGallery;
    });
    XFile? image;
    try {
      if (fromGallery) {
        await _syncCamera();
        if (!mounted) return;
        image =
            await (widget.pickImage?.call() ??
                ImagePicker().pickImage(
                  source: ImageSource.gallery,
                  requestFullMetadata: false,
                ));
      } else {
        image = await camera.takePicture();
      }
      if (mounted && image != null && widget.remaining != 0) {
        await widget.onImage(image);
      }
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          message: fromGallery
              ? 'Unable to open your photos. Check photo access in Settings and try again.'
              : 'Unable to take a photo. Please try again.',
        );
      }
    } finally {
      if (!fromGallery && image != null && image.path.isNotEmpty) {
        // 촬영 임시 파일만 지운다. 갤러리에서 선택한 원본에는 손대지 않는다.
        try {
          await File(image.path).delete();
        } on FileSystemException {
          // 운영체제가 이미 임시 파일을 정리했을 수 있다.
        }
      }
      if (mounted) {
        setState(() {
          _acquiring = false;
          _galleryOpen = false;
        });
        if (fromGallery) unawaited(_syncCamera());
      }
    }
  }

  /// 플래시가 있는 기기에서만 토치 상태를 바꾼다.
  Future<void> _toggleFlash(CameraController camera) async {
    if (_changingFlash || _acquiring || _camera != camera) return;
    setState(() => _changingFlash = true);
    try {
      await camera.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      if (mounted && _camera == camera) setState(() => _torch = !_torch);
    } on CameraException {
      if (mounted && _camera == camera) {
        showAppToast(context, message: 'Flash is unavailable.');
      }
    } finally {
      if (mounted) setState(() => _changingFlash = false);
    }
  }

  /// 권한을 다시 허용할 수 있도록 기기의 앱 설정으로 이동한다.
  Future<void> _openSettings() async {
    try {
      if (await _settings.invokeMethod<bool>('open') == true) return;
    } on PlatformException {
      // 설정 실행에 실패하면 사용자가 직접 이동할 수 있게 안내한다.
    } on MissingPluginException {
      // 앱 설정으로 이동할 수 없는 실행 환경도 같은 안내를 사용한다.
    }
    if (mounted) {
      showAppToast(context, message: 'Open Settings to check camera access.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    final remaining = widget.remaining;
    // TODO: 잔여 횟수가 0일 때 한도 소진 안내 화면을 연결한다.
    final canAcquire = remaining != 0 && !_acquiring && !_changingFlash;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppPalette.neutral950,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xs,
                  AppSpacing.xs,
                  AppSpacing.xs,
                  0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _CameraControl(
                      label: 'Close camera',
                      onPressed: () => Navigator.of(context).pop(),
                      child: receiptCameraAsset('close'),
                    ),
                    if (remaining != null)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppPalette.neutral700,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: 6,
                          ),
                          child: Text(
                            remaining == 1
                                ? '1 scan left'
                                : '$remaining scans left',
                            style: AppTypography.bodyMediumStrong.copyWith(
                              color: AppTokens.textInverse,
                            ),
                          ),
                        ),
                      ),
                    _CameraControl(
                      label: _torch ? 'Turn flash off' : 'Turn flash on',
                      onPressed: camera == null || _changingFlash || _acquiring
                          ? null
                          : () => _toggleFlash(camera),
                      child: ColorFiltered(
                        colorFilter: ColorFilter.mode(
                          _torch ? AppTokens.brandLime : AppTokens.textInverse,
                          BlendMode.srcIn,
                        ),
                        child: receiptCameraAsset('flash'),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ReceiptCameraPreview(
                  camera: camera,
                  error: _cameraError,
                  onOpenSettings: _openSettings,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  36,
                  AppSpacing.lg,
                  36,
                  AppSpacing.md,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _CameraControl(
                      label: 'Open gallery',
                      onPressed: canAcquire ? () => _acquireImage() : null,
                      child: const SizedBox.expand(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppPalette.neutral600,
                            borderRadius: BorderRadius.all(Radius.circular(12)),
                          ),
                        ),
                      ),
                    ),
                    _CameraControl(
                      label: 'Take photo',
                      size: 76,
                      onPressed: camera != null && canAcquire
                          ? () => _acquireImage(camera: camera)
                          : null,
                      child: receiptCameraAsset('shutter'),
                    ),
                    const SizedBox(width: AppSpacing.fiveXL),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 카메라 컨트롤의 터치 크기와 비활성 상태를 통일한다.
class _CameraControl extends StatelessWidget {
  const _CameraControl({
    required this.label,
    required this.onPressed,
    required this.child,
    this.size = 48,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: IconButton(
      tooltip: label,
      iconSize: size,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        overlayColor: Colors.transparent,
      ),
      onPressed: onPressed,
      icon: Opacity(opacity: onPressed == null ? 0.4 : 1, child: child),
    ),
  );
}
