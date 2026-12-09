import 'package:ethio_booking/models/booking_models.dart';
import 'package:ethio_booking/models/provider_models.dart';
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
  group('customer side', () {
    test('a declined request is its own status, not upcoming', () {
      final b = _booking('declined');
      expect(b.status, BookingStatus.declined);
      expect(b.canCancel, isFalse);
      expect(b.canReschedule, isFalse);
      expect(upcomingCount([b]), 0);
    });

    test('an expired request is its own status, not upcoming', () {
      final b = _booking('expired');
      expect(b.status, BookingStatus.expired);
      expect(b.canCancel, isFalse);
      expect(upcomingCount([b]), 0);
    });

    test('both are listed with the cancelled bookings', () {
      expect(endedStatuses, contains(BookingStatus.declined));
      expect(endedStatuses, contains(BookingStatus.expired));
      expect(endedStatuses, contains(BookingStatus.cancelled));
    });
  });

  group('provider side', () {
    test('reads DECLINED and EXPIRED from the server', () {
      expect(
        ProviderAppointmentStatus.fromApi('DECLINED'),
        ProviderAppointmentStatus.declined,
      );
      expect(
        ProviderAppointmentStatus.fromApi('EXPIRED'),
        ProviderAppointmentStatus.expired,
      );
    });

    test('neither holds a slot, needs action, or counts as revenue', () {
      for (final s in [
        ProviderAppointmentStatus.declined,
        ProviderAppointmentStatus.expired,
      ]) {
        expect(s.isActive, isFalse);
        expect(s.needsAction, isFalse);
        expect(s.countsTowardRevenue, isFalse);
      }
    });

    test('declining sends DECLINED', () {
      expect(ProviderAppointmentStatus.declined.apiValue, 'DECLINED');
    });
  });
}
