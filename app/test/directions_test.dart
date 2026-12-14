import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:ethio_booking/services/links.dart';
import 'package:ethio_booking/services/location_service.dart';
import 'package:ethio_booking/services/provider_api.dart';
import 'package:ethio_booking/widgets/pin_spot_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api implements ProviderApi {
  String? asked;

  @override
  Future<({double lat, double lng})> spotFromMapsLink(String mapsLink) async {
    asked = mapsLink;
    return (lat: 9.0346, lng: 38.7525);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('directions go to the pin when there is one', () {
    expect(
      directionsTo(
        name: 'Abebe',
        address: 'Bole',
        lat: 9.0346,
        lng: 38.7525,
      ).toString(),
      'https://www.google.com/maps/dir/?api=1&destination=9.0346%2C38.7525',
    );
    expect(
      directionsTo(name: 'Abebe', address: 'Bole').queryParameters['query'],
      'Abebe, Bole',
    );
  });

  test('a business page carries its pin', () {
    final ServiceProviderModel p = ServiceProviderModel.fromApi(
      <String, dynamic>{
        'id': 'p1',
        'name': 'Abebe Barber',
        'rating': 4.8,
        'reviewCount': 3,
        'location': 'Bole',
        'startingPriceETB': 200,
        'categoryId': 'barber',
        'categoryName': 'Barber',
        'isVerified': false,
        'coords': <String, dynamic>{'lat': 9.0346, 'lng': 38.7525},
      },
    );
    expect(p.lat, 9.0346);
    expect(p.lng, 38.7525);
  });

  testWidgets('an owner can paste a Google Maps link instead of GPS', (
    tester,
  ) async {
    final _Api api = _Api();
    Spot? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async => got = await chooseSpot(c, api: api),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste a Google Maps link'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'https://maps.app.goo.gl/abc',
    );
    await tester.pump();
    await tester.tap(find.text('Use this spot'));
    await tester.pumpAndSettle();
    expect(api.asked, 'https://maps.app.goo.gl/abc');
    expect(got, const Spot(9.0346, 38.7525));
  });
}
