import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/provider_booking_rules.dart';
import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/screens/provider_dashboard_screen.dart';
import 'package:ethio_booking/widgets/provider_appointment_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime now = DateTime(2026, 12, 10, 15);

ProviderAppointmentModel appt(
  String id,
  ProviderAppointmentStatus status,
  DateTime start, {
  String name = 'Abebe',
  double price = 300,
}) => ProviderAppointmentModel(
  id: id,
  customerName: name,
  customerPhone: '+251911223344',
  serviceName: 'Haircut',
  start: start,
  durationMinutes: 30,
  priceETB: price,
  status: status,
);

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('booking card', () {
    testWidgets('shows the day, and accepting sends at once', (tester) async {
      final sent = <ProviderAction>[];
      await tester.pumpWidget(
        host(
          ProviderAppointmentCard(
            appointment: appt(
              'a',
              ProviderAppointmentStatus.pending,
              DateTime(2026, 12, 11, 17, 30),
            ),
            now: now,
            onAction: (a) async => sent.add(a),
          ),
        ),
      );
      expect(find.textContaining('Tomorrow · 5:30 PM'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(sent, [ProviderAction.accept]);
    });

    testWidgets('declining asks first', (tester) async {
      final sent = <ProviderAction>[];
      await tester.pumpWidget(
        host(
          ProviderAppointmentCard(
            appointment: appt('a', ProviderAppointmentStatus.pending, now),
            now: now,
            onAction: (a) async => sent.add(a),
          ),
        ),
      );
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(find.text('Decline this request?'), findsOneWidget);
      await tester.tap(find.text('Keep it'));
      await tester.pumpAndSettle();
      expect(sent, isEmpty);

      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Decline'));
      await tester.pumpAndSettle();
      expect(sent, [ProviderAction.decline]);
    });

    testWidgets('a no-show reads as a no-show, with no buttons', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          ProviderAppointmentCard(
            appointment: appt('a', ProviderAppointmentStatus.noShow, now),
            now: now,
            onAction: (_) async {},
          ),
        ),
      );
      expect(find.text('No-show'), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  group('dashboard', () {
    final business = ProviderBusinessModel(
      id: 'b',
      name: 'Test Barber',
      category: const CategoryModel(
        id: 'barber',
        titleEn: 'Barber',
        titleAm: 'ፀጉር',
        icon: Icons.content_cut,
      ),
      area: 'Bole',
      isVerified: false,
      rating: 0,
      reviewCount: 0,
      openTime: 9,
      closeTime: 18,
    );

    testWidgets('shows waiting requests and today, with real counts', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ProviderDashboardScreen(
            business: business,
            now: now,
            appointments: [
              appt(
                'r1',
                ProviderAppointmentStatus.pending,
                DateTime(2026, 12, 12, 9),
                name: 'Selam',
              ),
              appt(
                't1',
                ProviderAppointmentStatus.confirmed,
                DateTime(2026, 12, 10, 17),
                name: 'Dawit',
                price: 500,
              ),
              appt(
                'x1',
                ProviderAppointmentStatus.cancelled,
                DateTime(2026, 12, 10, 18),
                name: 'Hana',
              ),
            ],
          ),
        ),
      );
      expect(find.text('Test Barber'), findsOneWidget);
      expect(find.text('Needs your answer'), findsOneWidget);
      expect(find.text('Selam'), findsOneWidget);
      expect(find.text('Dawit'), findsOneWidget);
      // Cancelled bookings are not on today's schedule or in the money.
      expect(find.text('Hana'), findsNothing);
      // Only Dawit's accepted 500 counts; Selam's request is on another day.
      expect(find.text('ETB 500'), findsNWidgets(2));
    });

    testWidgets('a request for today is not money yet', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ProviderDashboardScreen(
            business: business,
            now: now,
            appointments: [
              appt(
                'r1',
                ProviderAppointmentStatus.pending,
                DateTime(2026, 12, 10, 17),
                price: 500,
              ),
            ],
          ),
        ),
      );
      expect(find.text('ETB 0'), findsOneWidget);
    });

    testWidgets('a quiet day says so', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ProviderDashboardScreen(
            business: business,
            now: now,
            appointments: const [],
          ),
        ),
      );
      expect(find.text('Needs your answer'), findsNothing);
      expect(find.textContaining('Nothing booked today'), findsOneWidget);
    });

    testWidgets('paused bookings show a banner', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ProviderDashboardScreen(
            business: business.copyWith(isAcceptingBookings: false),
            now: now,
            appointments: const [],
            onToggleAccepting: () {},
          ),
        ),
      );
      expect(find.textContaining('Bookings are paused'), findsOneWidget);
      expect(find.text('Resume'), findsOneWidget);
    });
  });
}
