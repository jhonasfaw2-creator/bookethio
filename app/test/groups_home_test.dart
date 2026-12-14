import 'package:ethio_booking/models/availability_models.dart';
import 'package:ethio_booking/models/booking_models.dart';
import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/models/service_model.dart';
import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const ServiceProviderModel _salon = ServiceProviderModel(
  id: 'p1',
  name: 'Lulit Beauty Salon',
  imageUrl: null,
  isVerified: false,
  rating: 4.9,
  reviewCount: 10,
  location: 'Kazanchis',
  startingPriceETB: 150,
  homeFeeETB: 100,
  category: CategoryModel(
    id: 'beauty',
    titleEn: 'Beauty',
    titleAm: 'ውበት',
    icon: Icons.face,
  ),
);

const ServiceModel _cut = ServiceModel(
  id: 's1',
  name: 'Hair styling',
  durationMinutes: 60,
  priceETB: 150,
  atHome: true,
);

BookingDraftModel _draft({int party = 1, String? address}) => BookingDraftModel(
  service: _cut,
  provider: _salon,
  date: DateTime(2026, 12, 20),
  slot: const TimeSlotModel(id: 't', hour: 9, minute: 0),
  partySize: party,
  homeAddress: address,
);

ProviderAppointmentModel _appt({int party = 1, String? address}) =>
    ProviderAppointmentModel(
      id: 'a',
      customerName: 'Abebe',
      customerPhone: '+251911223344',
      serviceName: 'Hair styling',
      start: DateTime(2026, 12, 20, 9),
      durationMinutes: 60,
      priceETB: 150,
      status: ProviderAppointmentStatus.confirmed,
      partySize: party,
      homeAddress: address,
    );

void main() {
  test('one person at the shop pays the service price', () {
    final BookingDraftModel d = _draft();
    expect(d.atHome, isFalse);
    expect(d.totalETB, 150);
  });

  test('a group pays the price for each person', () {
    expect(_draft(party: 3).totalETB, 450);
  });

  test('a home visit adds the business fee once', () {
    final BookingDraftModel d = _draft(party: 2, address: 'Bole, near Edna');
    expect(d.atHome, isTrue);
    expect(d.totalETB, 400);
  });

  test('the business sees group and home visit on the booking line', () {
    expect(_appt().serviceLine, 'Hair styling');
    expect(
      _appt(party: 3, address: 'Bole').serviceLine,
      'Hair styling · 3 people · home visit',
    );
  });

  test('services read whether they go to the customer', () {
    final ServiceModel s = ServiceModel.fromApi(<String, dynamic>{
      'id': 's1',
      'name': 'Braids',
      'durationMinutes': 120,
      'priceETB': 900,
      'atHome': true,
    });
    expect(s.atHome, isTrue);
  });
}
