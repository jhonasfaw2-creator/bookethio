import 'package:ethio_booking/models/booking_models.dart';
import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/services/admin_api.dart';
import 'package:flutter_test/flutter_test.dart';

// Shapes copied from the backend's response schemas (bookings/schemas.ts, admin/schemas.ts).
void main() {
  test("a customer's booking carries the server's reference", () {
    final booking = CustomerBookingModel.fromApi({
      'id': '6f1c2a9e-0000-4000-8000-000000000001',
      'reference': 'BE-7KQ2MX',
      'status': 'confirmed',
      'scheduledAt': '2026-12-10T07:30:00.000Z',
      'priceETB': 250,
      'notes': null,
      'provider': {'id': 'p1', 'name': 'Abebe Barber', 'location': 'Bole'},
      'service': {'id': 's1', 'name': 'Haircut', 'durationMinutes': 30},
      'guestName': null,
      'guestPhone': null,
    });
    expect(booking.reference, 'BE-7KQ2MX');
  });

  test("a provider's appointment carries the server's reference", () {
    final appointment = ProviderAppointmentModel.fromApi({
      'id': 'b1',
      'reference': 'BE-7KQ2MX',
      'customerName': 'Selam',
      'customerPhone': '+251911000010',
      'serviceName': 'Haircut',
      'start': '2026-12-10T07:30:00.000Z',
      'durationMinutes': 30,
      'priceETB': 250,
      'status': 'CONFIRMED',
      'notes': null,
    });
    expect(appointment.reference, 'BE-7KQ2MX');
  });

  test("an admin's booking carries the server's reference", () {
    final booking = AdminApi.bookingFromJson({
      'id': 'b1',
      'reference': 'BE-7KQ2MX',
      'customerName': 'Selam',
      'businessName': 'Abebe Barber',
      'serviceName': 'Haircut',
      'amountETB': 250,
      'scheduledAt': '2026-12-10T07:30:00.000Z',
      'status': 'CONFIRMED',
    });
    expect(booking.reference, 'BE-7KQ2MX');
  });
}
