import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/screens/provider_business_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const business = ProviderBusinessModel(
  id: 'b',
  name: 'Abebe Barbershop',
  category: CategoryModel(
    id: 'barber',
    titleEn: 'Barber',
    titleAm: '',
    icon: Icons.content_cut,
  ),
  area: 'Bole',
  isVerified: false,
  rating: 4.8,
  reviewCount: 32,
  openTime: 9,
  closeTime: 19,
);

const services = [
  ProviderServiceModel(
    id: 's1',
    name: 'Haircut',
    durationMinutes: 45,
    priceETB: 350,
  ),
  ProviderServiceModel(
    id: 's2',
    name: 'Shave',
    durationMinutes: 30,
    priceETB: 250,
    isActive: false,
  ),
];

void main() {
  testWidgets('rows show the current settings and a missing payout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: ProviderBusinessScreen(
          business: business,
          services: services,
          payout: PayoutInfo(available: true, ready: false),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('1 on offer · 1 paused'), findsOneWidget);
    expect(find.text('Not set yet'), findsOneWidget);
    expect(find.text('Waiting for review'), findsOneWidget);
    expect(find.text('View page'), findsOneWidget);
  });

  testWidgets('a set payout names the bank and the last digits', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: ProviderBusinessScreen(
          business: business,
          services: services,
          payout: PayoutInfo(
            available: true,
            ready: true,
            bankName: 'telebirr',
            accountNumberEnd: '5678',
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    // Money settings sit in a closed group until it's opened.
    expect(find.text('telebirr ·••• 5678'), findsNothing);
    await tester.tap(find.text('Money and booking rules'));
    await tester.pumpAndSettle();
    expect(find.text('telebirr ·••• 5678'), findsOneWidget);
  });

  testWidgets('a missing payout keeps its group open', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: ProviderBusinessScreen(
          business: business,
          services: services,
          payout: PayoutInfo(available: true, ready: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Deposit'), findsOneWidget);
    expect(find.text('Loyalty card'), findsNothing);
    await tester.tap(find.text('Customers and growth'));
    await tester.pumpAndSettle();
    expect(find.text('Loyalty card'), findsOneWidget);
  });

  testWidgets('services are split into regular and premium', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProviderServicesPage(
          read: () => const <ProviderServiceModel>[
            ProviderServiceModel(
              id: 's1',
              name: 'Haircut',
              durationMinutes: 30,
              priceETB: 200,
            ),
            ProviderServiceModel(
              id: 's3',
              name: 'Royal shave',
              durationMinutes: 60,
              priceETB: 600,
              isPremium: true,
              included: <String>['Hot towel'],
            ),
          ],
          onAdd: ({bool premium = false}) async {},
        ),
      ),
    );
    expect(find.text('Premium'), findsOneWidget);
    expect(find.textContaining('ETB 600 · 1 included'), findsOneWidget);
    expect(find.text('Add a premium service'), findsOneWidget);
  });

  testWidgets('switching a service rereads the live list', (tester) async {
    List<ProviderServiceModel> live = services;
    await tester.pumpWidget(
      MaterialApp(
        home: ProviderServicesPage(
          read: () => live,
          onToggle: (s) async {
            live = [
              for (final x in live)
                x.id == s.id ? x.copyWith(isActive: !x.isActive) : x,
            ];
          },
        ),
      ),
    );
    expect(find.text('30 min · ETB 250 · paused'), findsOneWidget);
    await tester.tap(find.byType(Switch).last);
    await tester.pump();
    expect(find.text('30 min · ETB 250'), findsOneWidget);
  });
}
