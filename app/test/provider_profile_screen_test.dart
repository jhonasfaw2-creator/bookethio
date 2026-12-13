import 'package:ethio_booking/design_system/app_theme.dart';
import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/service_model.dart';
import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:ethio_booking/screens/provider_profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const ServiceProviderModel _salon = ServiceProviderModel(
  id: 'p1',
  name: 'Lulit Beauty Salon',
  imageUrl: null,
  isVerified: false,
  rating: 4.9,
  reviewCount: 528,
  location: 'Kazanchis',
  startingPriceETB: 300,
  category: CategoryModel(
    id: 'beauty',
    titleEn: 'Beauty',
    titleAm: 'ውበት',
    icon: Icons.face,
  ),
);

const List<ServiceModel> _services = <ServiceModel>[
  ServiceModel(
    id: 's1',
    name: 'Hair styling',
    durationMinutes: 60,
    priceETB: 400,
    depositETB: 120,
  ),
  ServiceModel(id: 's2', name: 'Braids', durationMinutes: 120, priceETB: 900),
];

Future<List<String>> _pump(WidgetTester tester) async {
  final List<String> booked = <String>[];
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: ProviderProfileScreen(
        provider: _salon,
        services: _services,
        reviews: const [],
        onBook: (ServiceModel s) => booked.add(s.id),
      ),
    ),
  );
  await tester.pump();
  return booked;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('the page shows the business, its services and the price', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Lulit Beauty Salon'), findsWidgets);
    expect(find.textContaining('528 reviews'), findsOneWidget);
    expect(find.text('Hair styling'), findsOneWidget);
    expect(find.text('1 hr · ETB 400 · ETB 120 to book'), findsOneWidget);
    expect(find.text('From ETB 400'), findsOneWidget);
    expect(find.text('A deposit holds your time'), findsOneWidget);
    // No free times were sent, so the page says so plainly.
    expect(
      find.textContaining('Tap Book to see the next free'),
      findsOneWidget,
    );
  });

  testWidgets('"+" books that service; Book starts with the first', (
    tester,
  ) async {
    final List<String> booked = await _pump(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Book Braids')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(booked, <String>['s2']);
    await tester.pump(const Duration(milliseconds: 700));

    await tester.tap(find.text('Book'));
    await tester.pump();
    expect(booked, <String>['s2', 's1']);
  });
}
