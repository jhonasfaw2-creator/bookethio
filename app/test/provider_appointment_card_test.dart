import 'package:ethio_booking/models/provider_booking_rules.dart';
import 'package:ethio_booking/models/provider_models.dart';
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
            onAction: (a, {String? reason}) async => sent.add(a),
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
            onAction: (a, {String? reason}) async => sent.add(a),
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
      await tester.tap(find.widgetWithText(FilledButton, 'Decline'));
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
            onAction: (_, {String? reason}) async {},
          ),
        ),
      );
      expect(find.text('No-show'), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    });
  });
}
