import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:ethio_booking/widgets/business_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _json(Object? nextFreeAt) => <String, dynamic>{
  'id': 'b1',
  'name': 'Abebe Barber',
  'coverUrl': null,
  'logoUrl': null,
  'isVerified': true,
  'rating': 4.5,
  'reviewCount': 3,
  'location': 'Bole, Addis Ababa',
  'startingPriceETB': 150,
  'categoryId': 'barber',
  'categoryName': 'Barber',
  'openTime': 8,
  'closeTime': 20,
  'nextFreeAt': nextFreeAt,
  'slug': 'abebe-barber',
};

void main() {
  group('next free time', () {
    final DateTime now = DateTime(2026, 12, 8, 12);
    String? label(DateTime at) =>
        ServiceProviderModel.nextSlotLabel(at.toUtc(), now);

    test('today shows only the time', () {
      expect(label(DateTime(2026, 12, 8, 14, 30)), '2:30 PM');
    });

    test('tomorrow says so', () {
      expect(label(DateTime(2026, 12, 9, 9)), 'tomorrow 9:00 AM');
    });

    test('later in the week shows the weekday', () {
      expect(label(DateTime(2026, 12, 10, 8)), 'Thu 8:00 AM');
      expect(label(DateTime(2026, 12, 14, 12)), 'Mon 12:00 PM');
    });

    test('the photo pill uses the short form', () {
      String? short(DateTime at) =>
          ServiceProviderModel.nextSlotLabel(at.toUtc(), now, short: true);
      expect(short(DateTime(2026, 12, 8, 14, 30)), 'Today 2:30 PM');
      expect(short(DateTime(2026, 12, 9, 10, 30)), 'Tomorrow 10:30 AM');
      expect(short(DateTime(2026, 12, 10, 8)), 'Thu 8:00 AM');
    });

    test('none means no label', () {
      expect(ServiceProviderModel.nextSlotLabel(null, now), isNull);
    });

    test('the list endpoint fills it from nextFreeAt', () {
      final ServiceProviderModel p = ServiceProviderModel.fromApi(
        _json('2026-12-08T11:00:00.000Z'),
      );
      expect(p.nextFreeAt, DateTime.utc(2026, 12, 8, 11));
      expect(ServiceProviderModel.fromApi(_json(null)).nextFreeAt, isNull);
      expect(
        ServiceProviderModel.fromDetailApi(
          _json('2026-12-08T11:00:00.000Z'),
        ).nextFreeAt,
        isNotNull,
      );
    });

    testWidgets('the rail card shows the pill only when there is a time', (
      WidgetTester tester,
    ) async {
      Future<void> pump(Object? at) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BusinessCard(
              provider: ServiceProviderModel.fromApi(_json(at)),
              onTap: () {},
              saved: false,
              onToggleSave: () {},
            ),
          ),
        ),
      );
      final DateTime soon = DateTime.now().add(const Duration(days: 1));
      await pump(soon.toUtc().toIso8601String());
      expect(find.textContaining('Tomorrow'), findsOneWidget);
      await pump(null);
      expect(find.textContaining('Tomorrow'), findsNothing);
    });
  });
}
