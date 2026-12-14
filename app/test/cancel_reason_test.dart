import 'package:ethio_booking/models/booking_models.dart';
import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/screens/bookings_screen.dart';
import 'package:ethio_booking/widgets/reason_chips.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CustomerBookingModel _booking(String status, String? by, String? why) =>
    CustomerBookingModel.fromApi(<String, dynamic>{
      'id': 'b1',
      'reference': 'BE-7KQ2MX',
      'status': status,
      'scheduledAt': '2026-12-18T07:30:00.000Z',
      'priceETB': 250,
      'notes': null,
      'provider': <String, dynamic>{
        'id': 'p1',
        'name': 'Abebe Barber',
        'location': 'Bole',
      },
      'service': <String, dynamic>{
        'id': 's1',
        'name': 'Haircut',
        'durationMinutes': 30,
      },
      'guestName': null,
      'guestPhone': null,
      'cancelledBy': by,
      'cancelReason': why,
    });

void main() {
  test('the customer sees who ended the booking and why', () {
    expect(
      cancelLine(_booking('cancelled', 'you', 'My plans changed')),
      'You cancelled · My plans changed',
    );
    expect(
      cancelLine(_booking('cancelled', 'business', 'Closed that day')),
      'The business cancelled · Closed that day',
    );
    expect(
      cancelLine(_booking('declined', 'business', null)),
      'The business said no',
    );
  });

  test('the business sees who cancelled and why', () {
    final ProviderAppointmentModel a =
        ProviderAppointmentModel.fromApi(<String, dynamic>{
          'id': 'b1',
          'reference': 'BE-7KQ2MX',
          'customerName': 'Selam',
          'customerPhone': '+251911000010',
          'serviceName': 'Haircut',
          'start': '2026-12-10T07:30:00.000Z',
          'durationMinutes': 30,
          'priceETB': 250,
          'status': 'CANCELLED',
          'notes': null,
          'cancelledBy': 'customer',
          'cancelReason': 'I booked by mistake',
        });
    expect(a.cancelledByCustomer, isTrue);
    expect(a.cancelReason, 'I booked by mistake');
    expect(a.copyWith(notes: 'x').cancelReason, 'I booked by mistake');
  });

  testWidgets('a business picks a reason, or none, before declining', (
    tester,
  ) async {
    String? result = 'not closed';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async => result = await showBusinessCancelSheet(
                c,
                title: 'Decline this request?',
                body: 'Selam will be told.',
                act: 'Decline',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fully booked'));
    await tester.pump();
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(result, 'Fully booked');

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
}
