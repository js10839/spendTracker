import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/home/widgets/receipt_date_sheet.dart';
import 'package:spending_tracker/home/widgets/receipt_editor.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Outfit')
      ..addFont(rootBundle.load('assets/fonts/Outfit-Variable.ttf'));
    await font.load();
  });

  Future<void> openSheet(
    WidgetTester tester,
    DateTime initial,
    ValueChanged<DateTime?> onResult,
  ) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => onResult(
                await showModalBottomSheet<DateTime>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ReceiptDateSheet(initialDate: initial),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> jumpWheel(WidgetTester tester, String part, int index) async {
    final wheel = tester.widget<ListWheelScrollView>(
      find.byKey(Key('receipt-date-$part')),
    );
    (wheel.controller! as FixedExtentScrollController).jumpToItem(index);
    await tester.pumpAndSettle();
  }

  testWidgets('receipt date opens the custom sheet and applies only Done', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReceiptEditor(
            date: DateTime(2026, 8, 24),
            title: 'Edit receipt',
            onCancel: () {},
            onSaved: (_) {},
            onSave: (_) async {},
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('receipt-date')));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(find.text('When did you pay?'), findsOneWidget);
    await jumpWheel(tester, 'day', 22);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Aug 24'), findsOneWidget);
    await tester.tap(find.byKey(const Key('receipt-date')));
    await tester.pumpAndSettle();
    await jumpWheel(tester, 'day', 22);
    await tester.tap(find.byKey(const Key('receipt-date-done')));
    await tester.pumpAndSettle();
    expect(find.text('Aug 23'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('month and year changes clamp the day including leap years', (
    tester,
  ) async {
    DateTime? result;
    await openSheet(tester, DateTime(2024, 1, 31), (value) => result = value);
    await jumpWheel(tester, 'month', 1);
    final day = tester.widget<ListWheelScrollView>(
      find.byKey(const Key('receipt-date-day')),
    );
    expect((day.controller! as FixedExtentScrollController).selectedItem, 28);
    await jumpWheel(tester, 'year', 2025 - 1900);
    expect((day.controller! as FixedExtentScrollController).selectedItem, 27);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(result, DateTime(2025, 2, 28));
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick dates synchronize all wheels before confirmation', (
    tester,
  ) async {
    DateTime? result;
    await openSheet(tester, DateTime(2024, 1, 31), (value) => result = value);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final label in ['Today', 'Yesterday']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      final date = label == 'Today'
          ? today
          : DateTime(today.year, today.month, today.day - 1);
      for (final entry in {
        'month': date.month - 1,
        'day': date.day - 1,
        'year': date.year - 1900,
      }.entries) {
        final wheel = tester.widget<ListWheelScrollView>(
          find.byKey(Key('receipt-date-${entry.key}')),
        );
        expect(
          (wheel.controller! as FixedExtentScrollController).selectedItem,
          entry.value,
        );
      }
      expect(result, isNull);
    }
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(result, DateTime(today.year, today.month, today.day - 1));
  });

  testWidgets('wheel responds to dragging and fits a short screen', (
    tester,
  ) async {
    DateTime? result;
    await openSheet(tester, DateTime(2026, 8, 24), (value) => result = value);
    await tester.drag(
      find.byKey(const Key('receipt-date-day')),
      const Offset(0, -44),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result, isNot(DateTime(2026, 8, 24)));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(320, 400);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
