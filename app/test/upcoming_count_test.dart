import 'package:ethio_booking/models/booking_models.dart';
import 'package:flutter_test/flutter_test.dart';

CustomerBookingModel _booking(String status) => CustomerBookingModel.fromApi({
  'id': 'b-$status',
  'reference': 'BE-7KQ2MX',
  'status': status,
  'scheduledAt': '2026-12-10T07:30:00.000Z',
  'priceETB': 250,
  'notes': null,
  'provider': {'id': 'p1', 'name': 'Abebe Barber', 'location': 'Bole'},
  'service': {'id': 's1', 'name': 'Haircut', 'durationMinutes': 30},
  'guestName': null,
  'guestPhone': null,
});

void main() {
  test('counts the bookings still to come, as the Upcoming tab shows them', () {
    final list = <CustomerBookingModel>[
      _booking('pending'),
      _booking('confirmed'),
      _booking('completed'),
      _booking('cancelled'),
    ];
    expect(upcomingCount(list), 2);
  });

  test('no bookings, no badge', () {
    expect(upcomingCount(const <CustomerBookingModel>[]), 0);
  });
}
