import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:spending_tracker/api/api_client.dart';
import 'package:spending_tracker/data/receipts/receipt_repository.dart';
import 'package:spending_tracker/models/parsed_receipt.dart';
import 'package:spending_tracker/home/receipt_scan_page.dart';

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

void main() {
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
      categories: categories,
    );
    expect(transaction.merchant, 'Receipt Store');
    expect(transaction.date, DateTime(2026, 11, 29));
    expect(transaction.paymentMethodId, isEmpty);
    expect(transaction.items.map((item) => item.categoryId), [
      'food-id',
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

  testWidgets(
    'gallery selection shows loading, then real receipt fields without saving',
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
      await tester.pump();
      expect(find.text('Scanning your receipt…'), findsOneWidget);
      response.complete(http.Response(jsonEncode(parsedJson()), 200));
      await tester.pumpAndSettle();
      expect(uploads, 1);
      expect(find.text('Edit receipt'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Receipt Store'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Apples'), findsOneWidget);
      expect(find.text('Matches the receipt total'), findsOneWidget);
      expect(find.text('Trader Joe’s'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('canceling gallery returns home and never uploads', (
    tester,
  ) async {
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
                    pickImage: () async => null,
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
    expect(find.byType(ReceiptScanPage), findsNothing);
    expect(find.text('Open scan'), findsOneWidget);
  });

  testWidgets('parse failure offers another gallery selection', (tester) async {
    var selections = 0;
    final api = ApiClient(
      baseUrl: Uri.parse('https://example.com'),
      accessToken: () => 'token',
      client: MockClient((_) async => http.Response('{}', 422)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ReceiptScanPage(
          repository: ReceiptRepository(api),
          date: DateTime(2026),
          methods: const [],
          categories: categories,
          onSave: (_) async {},
          pickImage: () async {
            selections++;
            return XFile.fromData(Uint8List.fromList([1]), name: 'bad.jpg');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to read this image.'), findsOneWidget);
    expect(find.text('Edit receipt'), findsNothing);
    await tester.tap(find.text('Choose another photo'));
    await tester.pumpAndSettle();
    expect(selections, 2);
    expect(tester.takeException(), isNull);
  });
}
