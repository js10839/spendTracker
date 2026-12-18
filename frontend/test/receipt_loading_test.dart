import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spending_tracker/home/widgets/receipt_loading_view.dart';

void main() {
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
      await tester.scrollUntilVisible(
        find.text("You can leave — we'll keep it as a draft for 7 days."),
        200,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
