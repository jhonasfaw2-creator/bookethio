import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/widgets/walk_in_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const ProviderServiceModel _cut = ProviderServiceModel(
  id: 's1',
  name: 'Haircut',
  durationMinutes: 30,
  priceETB: 200,
  isActive: true,
);

void main() {
  test('walk-ins read as walk-ins on the business side', () {
    final ProviderAppointmentModel a =
        ProviderAppointmentModel.fromApi(<String, dynamic>{
          'id': 'b1',
          'customerName': 'Dawit',
          'customerPhone': '+251911000010',
          'serviceName': 'Haircut',
          'start': '2026-12-13T07:30:00.000Z',
          'durationMinutes': 30,
          'priceETB': 200,
          'status': 'IN_PROGRESS',
          'notes': null,
          'source': 'walk_in',
        });
    expect(a.isWalkIn, isTrue);
    expect(a.serviceLine, 'Haircut · walk-in');
  });

  testWidgets('one service is picked for you; now or a later time today', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    WalkInDraft? got;
    final DateTime now = DateTime(2026, 12, 13, 15, 10);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async => got = await showWalkInSheet(
                c,
                services: const <ProviderServiceModel>[_cut],
                clock: () => now,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('3:30 PM'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Dawit');
    await tester.tap(find.text('Start now'));
    await tester.pumpAndSettle();
    expect(got?.serviceId, 's1');
    expect(got?.startsAt, isNull);
    expect(got?.name, 'Dawit');

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3:30 PM'));
    await tester.pump();
    await tester.tap(find.text('Add walk-in'));
    await tester.pumpAndSettle();
    expect(got?.startsAt, DateTime(2026, 12, 13, 15, 30));
  });
}
