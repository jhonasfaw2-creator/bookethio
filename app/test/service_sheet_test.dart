import 'package:ethio_booking/widgets/service_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<ServiceDraft?> fill(
    WidgetTester tester,
    Future<void> Function() steps, {
    ServiceDraft? initial,
  }) async {
    ServiceDraft? out;
    if (tester.view.physicalSize.height != 420) {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async =>
                  out = await showServiceSheet(c, initial: initial),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await steps();
    return out;
  }

  Finder field(int i) => find.byType(TextField).at(i);

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('a premium service keeps each included item as a chip', (
    tester,
  ) async {
    final ServiceDraft? d = await fill(tester, () async {
      await tester.enterText(field(0), 'Royal shave');
      await tester.enterText(field(1), '450');
      await tap(tester, '45 min');
      await tap(tester, 'Premium');
      await tester.enterText(field(2), 'hot towel, ');
      await tester.pump();
      expect(find.text('Hot towel'), findsOneWidget);
      await tester.enterText(field(2), 'Beard oil');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tap(tester, 'Add service');
    });
    expect(d?.name, 'Royal shave');
    expect(d?.priceETB, 450);
    expect(d?.minutes, 45);
    expect(d?.premium, isTrue);
    expect(d?.included, <String>['Hot towel', 'Beard oil']);
  });

  testWidgets('premium needs at least one item before it can be saved', (
    tester,
  ) async {
    await fill(tester, () async {
      await tester.enterText(field(0), 'Cut');
      await tester.enterText(field(1), '200');
      await tap(tester, 'Premium');
      await tap(tester, 'Add service');
      expect(find.text('New premium service'), findsOneWidget);
    });
  });

  testWidgets('editing an existing premium service keeps its items', (
    tester,
  ) async {
    final ServiceDraft? d = await fill(
      tester,
      () async {
        await tap(tester, 'Save');
      },
      initial: const ServiceDraft(
        name: 'Spa',
        minutes: 50,
        priceETB: 900,
        premium: true,
        included: <String>['Tea'],
      ),
    );
    expect(d?.minutes, 50);
    expect(d?.included, <String>['Tea']);
  });

  testWidgets('the sheet scrolls instead of overflowing on a short screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await fill(tester, () async {
      await tap(tester, 'Premium');
      expect(tester.takeException(), isNull);
    });
  });
}
