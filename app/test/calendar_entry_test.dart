import 'package:ethio_booking/models/booking_models.dart';
import 'package:ethio_booking/services/calendar_service.dart';
import 'package:flutter_test/flutter_test.dart';

CustomerBookingModel _booking({String? phone, String? address}) =>
    CustomerBookingModel.fromApi(<String, dynamic>{
      'id': 'b1',
      'reference': 'BE-7KQ2MX',
      'status': 'confirmed',
      'scheduledAt': '2026-12-18T07:30:00.000Z',
      'priceETB': 250,
      'notes': null,
      'provider': <String, dynamic>{
        'id': 'p1',
        'name': 'Abebe Barber',
        'location': 'Bole',
        'phone': phone,
        'address': address,
      },
      'service': <String, dynamic>{
        'id': 's1',
        'name': 'Haircut',
        'durationMinutes': 45,
      },
      'guestName': null,
      'guestPhone': null,
    });

void main() {
  test('the calendar entry spans the service and names the place', () {
    final CustomerBookingModel b = _booking(
      phone: '+251911223344',
      address: 'Bole Road, near Edna Mall',
    );
    final CalendarEntry e = CalendarEntry.of(b);
    expect(e.title, 'Haircut at Abebe Barber');
    expect(e.end.difference(e.start), const Duration(minutes: 45));
    expect(e.start, DateTime.parse('2026-12-18T07:30:00.000Z').toLocal());
    expect(e.location, 'Abebe Barber, Bole Road, near Edna Mall');
    expect(e.notes, contains('BE-7KQ2MX'));
    expect(e.notes, contains('+251911223344'));
  });

  test('without an address the area is used', () {
    expect(CalendarEntry.of(_booking()).location, 'Abebe Barber, Bole');
  });

  test('bookings carry the business phone for the Call button', () {
    expect(_booking(phone: '+251911223344').provider.phone, '+251911223344');
  });
}
