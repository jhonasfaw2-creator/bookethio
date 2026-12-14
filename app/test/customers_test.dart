import 'package:ethio_booking/screens/provider_customers_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final BusinessCustomer _sara = BusinessCustomer(
  phone: '+251911223344',
  name: 'Sara Bekele',
  visits: 3,
  upcoming: 1,
  noShows: 0,
  spentETB: 600,
  lastVisitAt: DateTime(2026, 12, 12, 10),
  nextVisitAt: DateTime(2026, 12, 20, 10),
);

class _Api implements CustomersApi {
  final List<(String, String)> notes = <(String, String)>[];

  @override
  Future<List<BusinessCustomer>> list() async => <BusinessCustomer>[
    _sara,
    const BusinessCustomer(
      phone: '+251922000000',
      name: 'Dawit',
      visits: 1,
      upcoming: 0,
      noShows: 1,
      spentETB: 0,
    ),
  ];

  @override
  @override
  Future<CardProgress?> giveReward(String phone) async => null;

  @override
  Future<(BusinessCustomer, List<CustomerVisit>, CardProgress?)> detail(
    String phone,
  ) async => (
    _sara,
    <CustomerVisit>[
      CustomerVisit(
        serviceName: 'Haircut',
        start: DateTime(2026, 12, 12, 10),
        status: 'COMPLETED',
        priceETB: 200,
        walkIn: true,
      ),
    ],
    const CardProgress(
      every: 5,
      reward: 'a free haircut',
      progress: 5,
      due: true,
    ),
  );

  @override
  Future<void> setNote(String phone, String note) async =>
      notes.add((phone, note));
}

void main() {
  test('a customer line says visits, last visit and spend', () {
    expect(customerLine(_sara), '3 visits · last 12 Dec · ETB 600');
  });

  testWidgets('search, open a customer, save a note', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final _Api api = _Api();
    await tester.pumpWidget(
      MaterialApp(
        home: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => ProviderCustomersScreen(api: api),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dawit'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'sara');
    await tester.pump();
    expect(find.text('Dawit'), findsNothing);

    await tester.tap(find.text('Sara Bekele'));
    await tester.pumpAndSettle();
    expect(find.text('Haircut · walk-in'), findsOneWidget);
    expect(find.text('Card full: give a free haircut.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Likes a low fade');
    await tester.pump();
    await tester.tap(find.text('Save note'));
    await tester.pumpAndSettle();
    expect(api.notes, <(String, String)>[
      ('+251911223344', 'Likes a low fade'),
    ]);
  });
}
