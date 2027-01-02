import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:camera/camera.dart' show CameraController, CameraDescription, CameraException, CameraLensDirection, CameraPreview, FlashMode, ResolutionPreset;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/auth/auth_service.dart';
import 'package:spending_tracker/data/users/receipt_quota_state.dart';
import 'package:spending_tracker/data/users/user_repository.dart';
import 'package:spending_tracker/data/receipts/receipt_repository.dart';
import 'package:spending_tracker/models/parsed_receipt.dart';
import 'package:spending_tracker/home/receipt_scan_page.dart';
import 'package:spending_tracker/models/user_models.dart';
import 'package:spending_tracker/profile/profile_page.dart';

/// 위젯 테스트에서 실제 카메라 대신 초기화·촬영 타이밍을 제어한다.
class _TestCamera extends CameraController {
  _TestCamera({this.ready, this.capture, this.onClose})
    : super(
        const CameraDescription(name: 'Rear', lensDirection: CameraLensDirection.back, sensorOrientation: 90),
        ResolutionPreset.high,
        enableAudio: false,
      );

  final Future<void>? ready;
  final Future<XFile> Function()? capture;
  final VoidCallback? onClose;

  @override
  Future<void> initialize() async {
    await ready;
    value = value.copyWith(isInitialized: true, previewSize: const Size(1280, 720));
  }

  @override
  Future<void> setFlashMode(FlashMode mode) async {
    value = value.copyWith(flashMode: mode);
  }

  @override
  Widget buildPreview() => const ColoredBox(color: Colors.green);

  @override
  Future<XFile> takePicture() => capture!.call();

  @override
  Future<void> dispose() async {
    onClose?.call();
    await super.dispose();
  }
}

/// 접근성 이름으로 카메라 버튼의 입력 가능 상태를 확인한다.
Finder _cameraButton(String label) =>
    find.byWidgetPredicate((widget) => widget is IconButton && widget.tooltip == label);

Map<String, Object?> parsedJson({Object? total = '11.30'}) => {
  'receipt': {
    'merchant': 'Receipt Store',
    'date': '2026-11-29',
    'currency': 'USD',
    'items': [
      {'name': 'Apples', 'price': '10.10', 'category': 'Grocery'},
      {'name': 'Coupon', 'price': '-1.00', 'category': 'Refund'},
      {'name': 'Bill', 'price': '1.00', 'category': 'Utilities & Bills'},
    ],
    'tax': '0.20',
    'tip': '1.00',
    'total': total,
  },
  'validation': {'status': 'pass', 'issues': []},
};

const categories = {
  'food-id': 'Food',
  'refund-id': 'Refund',
  'bill-id': 'Utilities & Bills',
};

/// 스캔을 시작한 회원과 초기화 이후의 사용량 응답을 제어한다.
class _ScanMember extends UnconfiguredAuthService {
  @override
  String get currentUserId => 'receipt-scan-member';
}

class _QuotaUsers extends UnconfiguredUserRepository implements ReceiptQuotaRepository {
  _QuotaUsers(this.load);
  final Future<ReceiptQuota> Function() load;
  int requests = 0;

  @override
  Future<ReceiptQuota> getReceiptQuota() {
    requests++;
    return load();
  }
}

/// 다른 스캔 테스트에 영향을 주지 않도록 인증과 저장소를 테스트별로 복원한다.
ReceiptQuotaState _useQuota(_QuotaUsers users) {
  final oldAuth = AuthService.instance;
  final oldUsers = UserRepository.instance;
  AuthService.instance = _ScanMember();
  UserRepository.instance = users;
  addTearDown(() {
    AuthService.instance = oldAuth;
    UserRepository.instance = oldUsers;
  });
  return ReceiptQuotaState.current!;
}

ReceiptQuota _quota(int remaining) =>
    ReceiptQuota(remaining: remaining, limit: 15, resetsAt: DateTime.utc(2027));

void main() {
  testWidgets('검토를 취소해도 이미 열린 프로필에 사용한 스캔 1회가 반영된다', (tester) async {
    final updatedQuota = Completer<ReceiptQuota>();
    var parsed = false;
    final users = _QuotaUsers(() async => parsed ? updatedQuota.future : _quota(15));
    final quota = _useQuota(users);
    final navigator = GlobalKey<NavigatorState>();
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com'),
      accessToken: () => 'token',
      client: MockClient((request) async {
        expect(request.url.path, '/receipts/parse');
        parsed = true;
        return http.Response(jsonEncode(parsedJson()), 200);
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      home: const ProfilePage(isMember: true),
    ));
    await tester.pumpAndSettle();
    expect(find.text('15'), findsOneWidget);
    unawaited(navigator.currentState!.push<void>(MaterialPageRoute(builder: (_) => ReceiptScanPage(
      repository: ReceiptRepository(api),
      date: DateTime(2026),
      methods: const [],
      categories: categories,
      quota: quota,
      onSave: (_) async => fail('Cancelling review must not save an expense'),
      createCamera: () async => _TestCamera(),
      pickImage: () async => XFile.fromData(Uint8List.fromList([1]), name: 'receipt.png'),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('15 scans left'), findsOneWidget);
    final requestsBeforeScan = users.requests;

    await tester.tap(_cameraButton('Open gallery'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('receipt-review-page')), findsOneWidget);
    expect(users.requests, requestsBeforeScan + 1);
    expect(updatedQuota.isCompleted, isFalse);
    await tester.tap(find.byKey(const Key('receipt-back')));
    await tester.pumpAndSettle();
    expect(find.text('15'), findsOneWidget);

    updatedQuota.complete(_quota(14));
    await tester.pumpAndSettle();
    expect(find.byType(ProfilePage), findsOneWidget);
    expect(find.text('14'), findsOneWidget);
  });

  for (final (detail, monthly) in [
    ('Monthly receipt scan limit reached', true),
    ('Too many receipt parsing requests. Try again in 12 seconds.', false),
  ]) {
    testWidgets('월간 한도 429만 서버 잔여량을 다시 조회한다: $monthly', (tester) async {
      var rejected = false;
      final users = _QuotaUsers(() async => _quota(rejected ? 0 : 2));
      final quota = _useQuota(users);
      final api = ApiClient(
        baseUrl: Uri.parse('https://example.com'),
        accessToken: () => 'token',
        client: MockClient((_) async {
          rejected = true;
          return http.Response(jsonEncode({'detail': detail}), 429);
        }),
      );
      addTearDown(api.close);
      await tester.pumpWidget(MaterialApp(home: ReceiptScanPage(
        repository: ReceiptRepository(api),
        date: DateTime(2026),
        methods: const [],
        categories: categories,
        quota: quota,
        onSave: (_) async {},
        createCamera: () async => _TestCamera(),
        pickImage: () async => XFile.fromData(Uint8List.fromList([1]), name: 'receipt.png'),
      )));
      await tester.pumpAndSettle();
      expect(find.text('2 scans left'), findsOneWidget);
      expect(users.requests, 1);

      await tester.tap(_cameraButton('Open gallery'));
      await tester.pumpAndSettle();
      expect(find.text(detail), findsOneWidget);
      expect(users.requests, monthly ? 2 : 1);
      expect(find.text('0 scans left'), monthly ? findsOneWidget : findsNothing);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text(monthly ? '0 scans left' : '2 scans left'), findsOneWidget);
      expect(tester.widget<IconButton>(_cameraButton('Open gallery')).onPressed, monthly ? isNull : isNotNull);
    });
  }

  test('public receipt upload needs no session; maps signed amounts and server IDs', () async {
    final bytes = Uint8List.fromList([137, 80, 78, 71]);
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com/api'),
      accessToken: () => null,
      client: MockClient((request) async {
        expect(request.url.path, '/api/receipts/parse');
        expect(request.method, 'POST');
        expect(request.headers.containsKey('Authorization'), isFalse);
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data;'),
        );
        expect(
          utf8.decode(request.bodyBytes, allowMalformed: true),
          contains('name="file"; filename="receipt.png"'),
        );
        expect(request.bodyBytes, containsAllInOrder(bytes));
        return http.Response(jsonEncode(parsedJson()), 200);
      }),
    );
    final parsed = await ReceiptRepository(api)
        .parse(XFile.fromData(bytes, name: 'receipt.png', path: 'receipt.png'));
    final transaction = parsed.toTransaction(
      fallbackDate: DateTime(2026, 12, 3),
      categories: {...categories, 'grocery-id': 'Grocery'},
    );
    expect(transaction.merchant, 'Receipt Store');
    expect(transaction.date, DateTime(2026, 11, 29));
    expect(transaction.paymentMethodId, isEmpty);
    expect(transaction.items.map((item) => item.categoryId), [
      'grocery-id',
      'refund-id',
      'bill-id',
    ]);
    expect(transaction.items.map((item) => item.amountCents), [
      1010,
      -100,
      100,
    ]);
    expect(transaction.taxCents, 20);
    expect(transaction.tipCents, 100);
    expect(parsed.totalCents, 1130);
  });

  test('receipt upload follows login, token refresh, and logout', () async {
    String? token;
    final headers = <String?>[];
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com'),
      accessToken: () => token,
      client: MockClient((request) async {
        headers.add(request.headers['Authorization']);
        return http.Response(jsonEncode(parsedJson()), 200);
      }),
    );
    addTearDown(api.close);
    final repository = ReceiptRepository(api);
    final image = XFile.fromData(Uint8List.fromList([1]), name: 'r.png');
    await repository.parse(image);
    token = 'login-token';
    await repository.parse(image);
    token = 'refreshed-token';
    await repository.parse(image);
    token = null;
    await repository.parse(image);
    expect(headers, [
      null,
      'Bearer login-token',
      'Bearer refreshed-token',
      null,
    ]);
  });

  test('rejected receipt token is not retried anonymously', () async {
    var requests = 0;
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com'),
      accessToken: () => 'invalid-token',
      client: MockClient((request) async {
        requests++;
        expect(request.headers['Authorization'], 'Bearer invalid-token');
        return http.Response('{}', 401);
      }),
    );
    addTearDown(api.close);
    await expectLater(
      ReceiptRepository(api)
          .parse(XFile.fromData(Uint8List.fromList([1]), name: 'r.png')),
      throwsA(
        isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401),
      ),
    );
    expect(requests, 1);
  });

  test('unreadable values stay empty; missing total is not invented', () {
    final data = (parsedJson(total: null)['receipt'] as Map<String, Object?>)
      ..['merchant'] = null
      ..['date'] = null;
    final parsed = ParsedReceipt(Map<String, dynamic>.from(data));
    final transaction = parsed.toTransaction(
      fallbackDate: DateTime(2026, 12, 3),
      categories: {},
    );
    expect(transaction.date, DateTime(2026, 12, 3));
    expect(transaction.merchant, '');
    expect(transaction.items.first.categoryId, '');
    expect(parsed.totalCents, isNull);
  });

  test('oversized images are rejected before HTTP upload', () async {
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com'),
      accessToken: () => 'token',
      client: MockClient((_) async {
        fail('Should not upload oversized image');
      }),
    );
    await expectLater(
      ReceiptRepository(api).parse(
        XFile.fromData(Uint8List(10 * 1024 * 1024 + 1), name: 'large.png'),
      ),
      throwsA(isA<ReceiptImageTooLarge>()),
    );
  });

  for (final total in ['11.30', null]) {
    testWidgets(
      'gallery selection opens the review without saving (original total: $total)',
      (tester) async {
        tester.view.physicalSize = const Size(402, 874);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final response = Completer<http.Response>();
        var uploads = 0;
        final api = ApiClient(
          baseUrl: Uri.parse('https://example.com'),
          accessToken: () => null,
          client: MockClient((_) {
            uploads++;
            return response.future;
          }),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: ReceiptScanPage(
              repository: ReceiptRepository(api),
              date: DateTime(2026, 12, 3),
              methods: const [],
              categories: categories,
              createCamera: () async => _TestCamera(),
              pickImage: () async => XFile.fromData(
                Uint8List.fromList([1, 2, 3]),
                name: 'receipt.jpg',
              ),
              onSave: (_) async {
                fail('Should wait for review and explicit Save');
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(_cameraButton('Open gallery'));
        await tester.pump();
        expect(find.text('Reading your receipt…'), findsOneWidget);
        response.complete(http.Response(jsonEncode(parsedJson(total: total)), 200));
        await tester.pumpAndSettle();
        expect(uploads, 1);
        expect(find.text('Edit receipt'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Receipt Store'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Apples'), findsOneWidget);
        expect(find.text(r'Save $11.30'), findsOneWidget);
        expect(find.byKey(const Key('receipt-verification-toast')), total == null ? findsNothing : findsOneWidget);
        expect(find.text('Trader Joe’s'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('갤러리를 취소하면 업로드 없이 카메라 프리뷰를 복구한다', (
    tester,
  ) async {
    var opened = 0;
    var closed = 0;
    var selections = 0;
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com'),
      accessToken: () => 'token',
      client: MockClient((_) async {
        fail('Cancel must not upload');
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => ReceiptScanPage(
                    repository: ReceiptRepository(api),
                    date: DateTime(2026),
                    methods: const [],
                    categories: categories,
                    onSave: (_) async {},
                    createCamera: () async {
                      opened++;
                      return _TestCamera(onClose: () => closed++);
                    },
                    pickImage: () async {
                      selections++;
                      return null;
                    },
                  ),
                ),
              ),
              child: const Text('Open scan'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open scan'));
    await tester.pumpAndSettle();
    expect(find.byType(CameraPreview), findsOneWidget);
    await tester.tap(_cameraButton('Open gallery'));
    await tester.pumpAndSettle();
    expect((opened, closed, selections), (2, 1, 1));
    expect(find.byType(ReceiptScanPage), findsOneWidget);
    expect(find.byType(CameraPreview), findsOneWidget);
  });

  for (final (status, detail, message) in [
    (502, 'Could not parse receipt', 'We couldn’t read this receipt. Retake the photo or add items yourself.'),
    (502, null, 'We couldn’t read this receipt. Retake the photo or add items yourself.'),
    (422, null, 'Unable to read this image.'),
    (422, 'Receipt contains no items', 'Receipt contains no items'),
    (429, 'Monthly receipt scan limit reached', 'Monthly receipt scan limit reached'),
    (422, '   ', 'Unable to read this image.'),
    (422, [{'msg': 'Field required'}], 'Unable to read this image.'),
  ]) {
    testWidgets('파싱 에러 메시지를 표시하고 재시도하면 카메라로 복귀한다 ($detail)', (tester) async {
      var selections = 0;
      final api = ApiClient(
        baseUrl: Uri.parse('https://example.com'),
        accessToken: () => 'token',
        client: MockClient((_) async => http.Response(jsonEncode({'detail': detail}), status)),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ReceiptScanPage(
            repository: ReceiptRepository(api),
            date: DateTime(2026),
            methods: const [],
            categories: categories,
            onSave: (_) async {},
            createCamera: () async => _TestCamera(),
            pickImage: () async {
              selections++;
              return XFile.fromData(Uint8List.fromList([1]), name: 'bad.jpg');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(_cameraButton('Open gallery'));
      await tester.pumpAndSettle();
      expect(find.textContaining(message), findsOneWidget);
      expect(find.text('Edit receipt'), findsNothing);
      expect(find.byType(CameraPreview), findsNothing);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(CameraPreview), findsOneWidget);
      await tester.tap(_cameraButton('Open gallery'));
      await tester.pumpAndSettle();
      expect(selections, 2);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('프리뷰를 페이드인하는 즉시 촬영할 수 있고 사진은 한 번만 파싱한다', (tester) async {
    final initialized = Completer<void>();
    final photo = Completer<XFile>();
    final response = Completer<http.Response>();
    var captures = 0;
    var uploads = 0;
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com'),
      accessToken: () => null,
      client: MockClient((_) {
        uploads++;
        return response.future;
      }),
    );
    await tester.pumpWidget(MaterialApp(
      home: ReceiptScanPage(
        repository: ReceiptRepository(api),
        date: DateTime(2026, 12, 3),
        methods: const [],
        categories: categories,
        onSave: (_) async {},
        createCamera: () async => _TestCamera(
          ready: initialized.future,
          capture: () {
            captures++;
            return photo.future;
          },
        ),
        pickImage: () async => throw StateError('Gallery must stay disabled during capture'),
      ),
    ));
    final shutter = _cameraButton('Take photo');
    final gallery = _cameraButton('Open gallery');
    expect(tester.getSize(shutter), const Size.square(76));
    expect(tester.getSize(gallery), const Size.square(48));
    expect(tester.widget<IconButton>(shutter).onPressed, isNull);
    initialized.complete();
    await tester.pump();
    expect(find.byType(CameraPreview), findsOneWidget);
    expect(tester.widget<IconButton>(shutter).onPressed, isNotNull);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.tap(shutter);
    await tester.tap(shutter);
    await tester.pump();
    expect(tester.widget<IconButton>(gallery).onPressed, isNull);
    photo.complete(XFile.fromData(Uint8List.fromList([1, 2, 3]), name: 'receipt.jpg'));
    await tester.pump();
    expect(find.text('Reading your receipt…'), findsOneWidget);
    expect((captures, uploads), (1, 1));
    response.complete(http.Response(jsonEncode(parsedJson()), 200));
    await tester.pumpAndSettle();
    expect(find.text('Edit receipt'), findsOneWidget);
  });

  for (final errorCode in ['CameraAccessDenied', 'CameraInitializationFailed']) {
    testWidgets('카메라 실패 시 설정과 갤러리를 열 수 있다 ($errorCode)', (tester) async {
      const channel = MethodChannel('dadali/app_settings');
      final messenger = tester.binding.defaultBinaryMessenger;
      var settingsOpened = 0;
      var picks = 0;
      final selection = Completer<XFile?>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'open');
        settingsOpened++;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final api = ApiClient(
        baseUrl: Uri.parse('https://example.com'),
        accessToken: () => null,
        client: MockClient((_) async => throw StateError('No photo was selected')),
      );
      await tester.pumpWidget(MaterialApp(
        home: ReceiptScanPage(
          repository: ReceiptRepository(api),
          date: DateTime(2026),
          methods: const [],
          categories: categories,
          onSave: (_) async {},
          createCamera: () async => throw CameraException(errorCode, null),
          pickImage: () {
            picks++;
            return selection.future;
          },
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(CameraPreview), findsNothing);
      expect(tester.widget<IconButton>(_cameraButton('Take photo')).onPressed, isNull);
      await tester.tap(find.text('Open Settings'));
      await tester.pump();
      expect(settingsOpened, 1);
      final gallery = _cameraButton('Open gallery');
      await tester.tap(gallery);
      await tester.tap(gallery);
      await tester.pump();
      expect(tester.widget<IconButton>(gallery).onPressed, isNull);
      selection.complete(null);
      await tester.pumpAndSettle();
      expect(picks, 1);
      expect(tester.widget<IconButton>(gallery).onPressed, isNotNull);
    });
  }

  testWidgets('백그라운드에서 돌아오면 카메라와 스캔 잔여량을 갱신한다', (tester) async {
    var opened = 0;
    var closed = 0;
    var remaining = 2;
    final users = _QuotaUsers(() async => _quota(remaining));
    final quota = _useQuota(users);
    final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => null);
    await tester.pumpWidget(MaterialApp(
      home: ReceiptScanPage(
        repository: ReceiptRepository(api),
        date: DateTime(2026),
        methods: const [],
        categories: categories,
        onSave: (_) async {},
        quota: quota,
        createCamera: () async {
          opened++;
          return _TestCamera(onClose: () => closed++);
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('2 scans left'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    // 앱이 일시정지된 동안에는 화면 갱신 없이 컨트롤러만 해제된다.
    await tester.pump();
    expect((opened, closed), (1, 1));
    remaining = 0;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect((opened, closed), (2, 1));
    expect(find.byType(CameraPreview), findsOneWidget);
    expect(users.requests, 2);
    expect(find.text('0 scans left'), findsOneWidget);
    expect(tester.widget<IconButton>(_cameraButton('Open gallery')).onPressed, isNull);
  });

  for (final quotaFailed in [false, true]) {
    testWidgets('API가 0을 확인한 경우만 카메라와 갤러리를 비활성화한다 ($quotaFailed)', (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final pending = Completer<ReceiptQuota>();
      final quota = _useQuota(_QuotaUsers(() => pending.future));
      final api = ApiClient(baseUrl: Uri.parse('https://example.com'), accessToken: () => null);
      await tester.pumpWidget(MaterialApp(
        home: ReceiptScanPage(
          repository: ReceiptRepository(api),
          date: DateTime(2026),
          methods: const [],
          categories: categories,
          onSave: (_) async {},
          quota: quota,
          createCamera: () async => _TestCamera(),
          pickImage: () async => null,
        ),
      ));
      await tester.pumpAndSettle();
      for (final label in ['Open gallery', 'Take photo']) {
        expect(tester.widget<IconButton>(_cameraButton(label)).onPressed, isNotNull);
      }
      if (quotaFailed) {
        pending.completeError(StateError('offline'));
      } else {
        pending.complete(_quota(0));
      }
      await tester.pumpAndSettle();
      for (final label in ['Open gallery', 'Take photo']) {
        final button = tester.widget<IconButton>(_cameraButton(label));
        expect(button.onPressed, quotaFailed ? isNotNull : isNull);
        expect((button.icon as Opacity).opacity, quotaFailed ? 1 : 0.4);
      }
      expect(find.text('0 scans left'), quotaFailed ? findsNothing : findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
