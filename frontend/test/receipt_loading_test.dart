import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/home/widgets/receipt_loading_view.dart';

void main() {
  testWidgets('skeleton expands downward and restarts from the first row', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ReceiptLoadingView()));
    double row(int index) => tester
        .widget<Align>(find.byKey(ValueKey('receipt-skeleton-row-$index')))
        .heightFactor!;
    final card = find.byKey(const Key('receipt-loading-skeleton'));
    final initialSize = tester.getSize(card);
    List<double> widths() => [
      for (var index = 0; index < 4; index++)
        tester
            .widget<Container>(
              find
                  .descendant(
                    of: find.byKey(ValueKey('receipt-skeleton-row-$index')),
                    matching: find.byType(Container),
                  )
                  .first,
            )
            .constraints!
            .maxWidth,
    ];
    final originalWidths = widths();
    await tester.pump(const Duration(milliseconds: 500));
    expect(row(0), greaterThan(row(1)));
    expect(row(1), greaterThan(0));
    expect(row(2), 0);
    await tester.pump(const Duration(milliseconds: 1200));
    for (var index = 0; index < 4; index++) {
      expect(row(index), 1);
    }
    expect(widths(), originalWidths);
    await tester.pump(const Duration(milliseconds: 301));
    final shuffledWidths = widths();
    expect(shuffledWidths, isNot(orderedEquals(originalWidths)));
    expect(shuffledWidths, unorderedEquals(originalWidths));
    expect(row(0), lessThan(1));
    expect(row(1), 0);
    expect(row(3), 0);
    await tester.pump(const Duration(milliseconds: 499));
    expect(widths(), shuffledWidths);
    expect(row(0), greaterThan(row(1)));
    expect(row(2), 0);
    await tester.pump(const Duration(milliseconds: 1200));
    for (var index = 0; index < 4; index++) {
      expect(row(index), 1);
    }
    expect(tester.getSize(card), initialSize);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading animates the spinner and skeleton until disposed', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ReceiptLoadingView()));
    final spinner = tester.widget<CircularProgressIndicator>(
      find.byKey(const Key('receipt-loading-spinner')),
    );
    final skeleton = tester.widget<AnimatedBuilder>(
      find
          .descendant(
            of: find.byKey(const Key('receipt-loading-skeleton')),
            matching: find.byType(AnimatedBuilder),
          )
          .first,
    );
    expect(find.text('Reading your receipt…'), findsOneWidget);
    expect(find.byKey(const Key('receipt-loading-skeleton')), findsOneWidget);
    expect(spinner.value, isNull);
    final motion = skeleton.animation as Animation<double>;
    final initial = motion.value;
    await tester.pump(const Duration(milliseconds: 400));
    expect(motion.value, isNot(initial));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'compact screen and large text remain scrollable with reduced motion',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 568),
              disableAnimations: true,
              textScaler: TextScaler.linear(2),
            ),
            child: const ReceiptLoadingView(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
      for (var index = 0; index < 4; index++) {
        expect(
          tester
              .widget<Align>(
                find.byKey(ValueKey('receipt-skeleton-row-$index')),
              )
              .heightFactor,
          1,
        );
      }
      final skeleton = find.byKey(const Key('receipt-loading-skeleton'));
      await tester.ensureVisible(skeleton);
      expect(skeleton.hitTestable(), findsOneWidget);
      expect(find.textContaining('You can leave'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
