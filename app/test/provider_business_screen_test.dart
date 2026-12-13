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

    expect(find.text('telebirr ·••• 5678'), findsOneWidget);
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
