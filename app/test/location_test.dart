import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:ethio_booking/services/location_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('distances read the way people say them', () {
    expect(distanceLabel(0.34), '350 m');
    expect(distanceLabel(1.24), '1.2 km');
    expect(distanceLabel(12.6), '13 km');
  });

  test('a spot goes to the server as lat,lng', () {
    const Spot s = Spot(9.0346, 38.7525);
    expect(s.query, '9.03460,38.75250');
    expect(s.toApi(), <String, double>{'lat': 9.0346, 'lng': 38.7525});
  });

  test('the business knows whether its spot is pinned', () {
    Map<String, dynamic> json(Object? coords) => <String, dynamic>{
      'id': 'b1',
      'businessName': 'Abel Barber',
      'categoryId': 'barber',
      'location': 'Bole',
      'status': 'PENDING',
      'coords': coords,
    };
    expect(ProviderBusinessModel.fromApi(json(null)).pinned, isFalse);
    expect(
      ProviderBusinessModel.fromApi(
        json(<String, dynamic>{'lat': 9.0, 'lng': 38.7}),
      ).pinned,
      isTrue,
    );
  });
}
