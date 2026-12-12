import 'dart:convert';

import 'package:ethio_booking/design_system/app_theme.dart';
import 'package:ethio_booking/design_system/widgets/glass_icon.dart';
import 'package:ethio_booking/screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _biz(String id, String name, String cat) => {
  'id': id,
  'name': name,
  'categoryId': cat,
  'categoryName': cat,
  'location': 'Bole, Addis Ababa',
  'rating': 4.8,
  'reviewCount': 12,
  'startingPriceETB': 300,
};

// The app's ApiClient is created once per test file, inside the first
// http.runWithClient zone, so every test shares this one client.
bool _down = false;
final MockClient _server = MockClient((req) async {
  if (_down) return http.Response('{"error":"down"}', 500);
  final Object body = switch (req.url.path) {
    '/categories' => {
      'categories': [
        for (final c in ['Barber', 'Beauty', 'Spa', 'Clinic'])
          {'id': c, 'name': c},
      ],
    },
    '/providers' => {
      'providers': [
        _biz('1', 'Kidist Nail Studio', 'Beauty'),
        _biz('2', 'Abebe Barbershop', 'Barber'),
      ],
    },
    _ => <String, Object>{},
  };
  return http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json'},
  );
});

Future<void> _pumpHome(
  WidgetTester tester, {
  required MockClient client,
  VoidCallback? onSearch,
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await http.runWithClient(() async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: HomeScreen(onOpenSearch: onSearch ?? () {}, onBook: (_) {}),
      ),
    );
    for (int i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }, () => client);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('a guest sees the search pill, category strip and businesses', (
    tester,
  ) async {
    int searches = 0;
    await _pumpHome(tester, client: _server, onSearch: () => searches++);

    expect(find.text('What do you need?'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Barber'), findsOneWidget);
    expect(find.text('Popular in Addis Ababa'), findsOneWidget);
    expect(find.text('Top rated'), findsOneWidget);
    expect(find.text('Kidist Nail Studio'), findsWidgets);
    // A guest has no bookings, so neither booking section shows.
    expect(find.text('Your next booking'), findsNothing);

    await tester.tap(
      find.bySemanticsLabel('Search. Any service in Addis Ababa, any time'),
    );
    expect(searches, 1);
    await tester.tap(find.text('View all').first);
    expect(searches, 2);

    // Picking a category in the strip renames the list after it.
    await http.runWithClient(() async {
      await tester.tap(find.text('Barber'));
      for (int i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }, () => _server);
    expect(find.text('Barber in Addis Ababa'), findsOneWidget);
  });

  testWidgets('when the server is down, Home says so and offers a retry', (
    tester,
  ) async {
    _down = true;
    addTearDown(() => _down = false);
    await _pumpHome(tester, client: _server);
    expect(find.text("We can't reach BOTA right now"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.textContaining('Popular in'), findsNothing);
    expect(find.text('Top rated'), findsNothing);
  });

  test('business types get their glass icon', () {
    expect(glassKindFor('Barbershop'), GlassKind.barber);
    expect(glassKindFor('Hair salon'), GlassKind.beauty);
    expect(glassKindFor('Dental clinic'), GlassKind.dental);
    expect(glassKindFor('medical'), GlassKind.clinic);
    expect(glassKindFor('Car wash'), GlassKind.car);
    expect(glassKindFor('Skincare'), isNot(GlassKind.car));
    expect(glassKindFor('Tailor'), GlassKind.all);
  });
}
