// KO: 공용 SVG 아이콘의 이름·크기·색상과 삭제 아이콘 변형을 정의하고 에셋을 렌더링한다. | EN: Defines and renders shared SVG icons with named assets, sizes, colors, and trash icon variants.

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'tokens.dart';

/// Figma의 Icons · Components(853:4363)에 있는 50개 원본 아이콘.
enum AppIconData {
  /// Icon/User (1388:8117).
  user('user.svg', '1388:8117', offset: Offset(2.2503, 0.9991)),

  /// Icon/Balloon (944:5840).
  balloon('balloon.svg', '944:5840', offset: Offset(0.7212, 0.0696)),

  /// Icon/Pet-Paw (944:5839).
  petPaw('pet_paw.svg', '944:5839', offset: Offset(-0.1439, 2.4302)),

  /// Icon/Smoking-Area (941:5835).
  smokingArea('smoking_area.svg', '941:5835', offset: Offset(-0.1439, -0.1439)),

  /// Icon/Beer-Pitch (941:5834).
  beerPitch('beer_pitch.svg', '941:5834', offset: Offset(-0.1439, -0.1439)),

  /// Icon/Graduation-Cap (941:5833).
  graduationCap(
    'graduation_cap.svg',
    '941:5833',
    offset: Offset(-0.1439, 1.3443),
  ),

  /// Icon/Laptop-Charging (941:5832).
  laptopCharging(
    'laptop_charging.svg',
    '941:5832',
    offset: Offset(-0.0989, 4.8239),
  ),

  /// Icon/Slider-Horizontal (853:5521).
  sliderHorizontal(
    'slider_horizontal.svg',
    '853:5521',
    offset: Offset(-0.1439, -0.1439),
    quarterTurns: 1,
  ),

  /// Icon/Chat-Bubble-Oval (853:5617).
  chatBubbleOval(
    'chat_bubble_oval.svg',
    '853:5617',
    offset: Offset(-0.1439, -0.1439),
  ),

  /// Icon/Shopping-Cart-1 (853:5614).
  shoppingCart1(
    'shopping_cart1.svg',
    '853:5614',
    offset: Offset(-0.1288, -0.1439),
  ),

  /// Icon/Shopping-Bag-Hand-Bag-2 (853:5613).
  shoppingBagHandBag2(
    'shopping_bag_hand_bag2.svg',
    '853:5613',
    offset: Offset(0.9115, -0.1439),
  ),

  /// Icon/School-Bus-Side (853:5612).
  schoolBusSide(
    'school_bus_side.svg',
    '853:5612',
    offset: Offset(0.1731, 3.0696),
  ),

  /// Icon/Pictures-Folder-Memories (853:5611).
  picturesFolderMemories(
    'pictures_folder_memories.svg',
    '853:5611',
    offset: Offset(-0.1439, 0.2856),
  ),

  /// Icon/Paintbrush-2 (853:5610).
  paintbrush2('paintbrush2.svg', '853:5610', offset: Offset(-0.1386, -0.1386)),

  /// Icon/Paint-Palette (853:5609).
  paintPalette(
    'paint_palette.svg',
    '853:5609',
    offset: Offset(0.0843, -0.1439),
  ),

  /// Icon/Health-Care-2 (853:5601).
  healthCare2('health_care2.svg', '853:5601', offset: Offset(2.6437, -0.1438)),

  /// Icon/Gift (853:5599).
  gift('gift.svg', '853:5599', offset: Offset(-0.1439, -0.1439)),

  /// Icon/Fork-Spoon (853:5597).
  forkSpoon('fork_spoon.svg', '853:5597', offset: Offset(0.7138, -0.1439)),

  /// Icon/Earth-Airplane (853:5594).
  earthAirplane(
    'earth_airplane.svg',
    '853:5594',
    offset: Offset(-0.1439, -0.0658),
  ),

  /// Icon/Coffee-Takeaway-Cup (853:5589).
  coffeeTakeawayCup(
    'coffee_takeaway_cup.svg',
    '853:5589',
    offset: Offset(1.5709, -0.1439),
  ),

  /// Icon/Subscription-Cashflow (853:5576).
  subscriptionCashflow(
    'subscription_cashflow.svg',
    '853:5576',
    offset: Offset(-0.1439, -0.1439),
  ),

  /// Icon/Signal-Full (853:5575).
  signalFull('signal_full.svg', '853:5575', offset: Offset(-0.1439, -0.1439)),

  /// Icon/Dollar-Coin (853:5558).
  dollarCoin('dollar_coin.svg', '853:5558', offset: Offset(-0.1439, -0.1439)),

  /// Icon/Discount-Percent-Circle (853:5557).
  discountPercentCircle(
    'discount_percent_circle.svg',
    '853:5557',
    offset: Offset(-0.1439, -0.1439),
  ),

  /// Icon/Bill-4 (853:5548).
  bill4('bill4.svg', '853:5548', offset: Offset(-0.1439, 1.9992)),

  /// Icon/Warning-Triangle (853:5545).
  warningTriangle(
    'warning_triangle.svg',
    '853:5545',
    offset: Offset(-0.1386, -0.1338),
  ),

  /// Icon/Star-2 (853:5541).
  star2('star2.svg', '853:5541', offset: Offset(-0.1439, -0.1439)),

  /// Icon/Shield-Check (853:5539).
  shieldCheck('shield_check.svg', '853:5539', offset: Offset(-0.0558, -0.0563)),

  /// Icon/Ringing-Bell-Notification (853:5538).
  ringingBellNotification(
    'ringing_bell_notification.svg',
    '853:5538',
    offset: Offset(-0.1439, 0.2857),
  ),

  /// Icon/Cloud-Warning (853:5528).
  cloudWarning('cloud_warning.svg', '853:5528', offset: Offset(-0.12, 3.1901)),

  /// Icon/Magnifying-Glass (853:5495).
  magnifyingGlass(
    'magnifying_glass.svg',
    '853:5495',
    offset: Offset(-0.1439, -0.1439),
  ),

  /// Icon/Horizontal-Menu-Circle (853:5490).
  horizontalMenuCircle(
    'horizontal_menu_circle.svg',
    '853:5490',
    offset: Offset(-0.1439, -0.1439),
  ),

  /// Icon/Delete-Keyboard (853:5484).
  deleteKeyboard(
    'delete_keyboard.svg',
    '853:5484',
    offset: Offset(1.9732, 4.3494),
  ),

  /// Icon/Check (853:5481).
  check('check.svg', '853:5481', offset: Offset(3.8006, 4.9618)),

  /// Icon/Film-Slate (853:5595).
  filmSlate('film_slate.svg', '853:5595', offset: Offset(0.456, 0.0831)),

  /// Icon/Camera-1 (853:5586).
  camera1('camera1.svg', '853:5586', offset: Offset(-0.1439, 2.4303)),

  /// Icon/Return-2 (853:5509).
  return2('return2.svg', '853:5509', offset: Offset(-0.1439, 1.5709)),

  /// Icon/Wallet (853:5578).
  wallet('wallet.svg', '853:5578', offset: Offset(-0.1439, 2.4301)),

  /// Icon/User-Circle-Single (853:5623).
  userCircleSingle(
    'user_circle_single.svg',
    '853:5623',
    offset: Offset(-0.1439, -0.1439),
  ),

  /// Icon/Home-3 (853:5603).
  home3('home3.svg', '853:5603', offset: Offset(-0.1439, -0.1439)),

  /// Icon/Home-4 (853:5604).
  home4('home4.svg', '853:5604', offset: Offset(-0.1439, 1.5709)),

  /// Icon/Add-1 (853:5474).
  add1('add1.svg', '853:5474', offset: Offset(-0.1439, -0.1439)),

  /// Icon/Delete-1 (853:5483).
  delete1('delete1.svg', '853:5483'),

  /// Icon/Pencil-Chubby (853:5522).
  pencilChubby('pencil_chubby.svg', '853:5522'),

  /// Icon/Chevron-Right (1385:7584).
  chevronRight('chevron_right.svg', '1385:7584'),

  /// Icon/Chevron-Left (1385:7586).
  chevronLeft('chevron_left.svg', '1385:7586'),

  /// Icon/Chevron-Down (1385:7588).
  chevronDown('chevron_down.svg', '1385:7588'),

  /// Icon/Lock (1385:7590).
  lock('lock.svg', '1385:7590'),

  /// Icon/Document (1385:7594).
  document('document.svg', '1385:7594'),

  /// Icon/Chevron-Up (1385:7599).
  chevronUp('chevron_up.svg', '1385:7599');

  const AppIconData(
    this.fileName,
    this.figmaNodeId, {
    this.offset = Offset.zero,
    this.quarterTurns = 0,
  });

  final String fileName;
  final String figmaNodeId;

  /// 24px 프레임 안에서 SVG의 원래 여백과 비대칭 위치를 유지한다.
  final Offset offset;
  final int quarterTurns;

  String get assetPath => 'assets/icons/library/$fileName';
}

/// 원본 SVG의 비율과 24px 프레임을 유지하며 기본 선 두께는 2px이다.
///
/// 색상 우선순위: [color] → IconTheme.color → AppTokens.textPrimary.
/// 장식용이면 라벨을 생략하고, 버튼의 접근성 라벨은 버튼에 지정한다.
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    this.size = 24,
    this.color,
    this.semanticLabel,
    double strokeWidth = 2,
  }) : _strokeWidth = strokeWidth,
       assert(strokeWidth > 0),
       assert(size == 16 || size == 20 || size == 24);

  /// Figma에서 명시한 하단 바 추가 버튼의 2.5px 선 예외.
  const AppIcon.bottomBarAdd({
    super.key,
    this.size = 24,
    this.color,
    this.semanticLabel,
  }) : icon = AppIconData.add1,
       _strokeWidth = 2.5,
       assert(size == 16 || size == 20 || size == 24);

  final AppIconData icon;
  final double size;
  final Color? color;
  final String? semanticLabel;
  final double _strokeWidth;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final baseColor = color ?? iconTheme.color ?? AppTokens.textPrimary;
    final resolvedColor = baseColor.withValues(
      alpha: baseColor.a * (iconTheme.opacity ?? 1),
    );
    return Semantics(
      label: semanticLabel,
      image: semanticLabel != null,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox.square(
            dimension: 24,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: icon.offset.dx,
                  top: icon.offset.dy,
                  child: RotatedBox(
                    quarterTurns: icon.quarterTurns,
                    child: SvgPicture(
                      _AppIconLoader(
                        icon.assetPath,
                        bundle: DefaultAssetBundle.of(context),
                        // 바깥 크기 변환을 상쇄해 최종 선 두께를 고정한다.
                        strokeWidth: _strokeWidth * 24 / size,
                      ),
                      fit: BoxFit.none,
                      allowDrawingOutsideViewBox: true,
                      clipBehavior: Clip.none,
                      colorFilter: ColorFilter.mode(
                        resolvedColor,
                        BlendMode.srcIn,
                      ),
                      excludeFromSemantics: true,
                    ),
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

/// 삭제 버튼에 쓰는 원본 휴지통 SVG를 버튼 색에 맞춰 표시한다.
class AppTrashIcon extends StatelessWidget {
  const AppTrashIcon({super.key, this.color = AppTokens.textInverse})
    : _assetPath = 'assets/home/swipe_delete.svg',
      _size = null;

  /// 편집 헤더에 있는 16×17px 휴지통의 원본 비율을 사용한다.
  const AppTrashIcon.toolbar({super.key, this.color = AppTokens.textPrimary})
    : _assetPath = 'assets/icons/library/trash.svg',
      _size = const Size(16, 17);

  final Color color;
  final String _assetPath;
  final Size? _size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    _assetPath,
    width: _size?.width,
    height: _size?.height,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    excludeFromSemantics: true,
  );
}

/// SVG 파일·경로·루트 크기는 보존하고 렌더링 시 선 스타일만 지정한다.
class _AppIconLoader extends SvgLoader<String> {
  const _AppIconLoader(
    this.assetPath, {
    required this.bundle,
    required this.strokeWidth,
  });

  final String assetPath;
  final AssetBundle bundle;
  final double strokeWidth;

  /// 번들을 현재 isolate에 두고 SVG 문자열만 컴파일 isolate에 전달한다.
  @override
  bool get provideSvgInIsolate => false;

  @override
  Future<String> prepareMessage(BuildContext? context) =>
      bundle.loadString(assetPath);

  @override
  String provideSvg(String? message) =>
      message!.replaceAll('stroke-width="2"', 'stroke-width="$strokeWidth"');

  @override
  bool operator ==(Object other) =>
      other is _AppIconLoader &&
      other.assetPath == assetPath &&
      other.bundle == bundle &&
      other.strokeWidth == strokeWidth;

  @override
  int get hashCode => Object.hash(assetPath, bundle, strokeWidth);
}
