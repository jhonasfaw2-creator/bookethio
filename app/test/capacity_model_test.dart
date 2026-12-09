import 'package:ethio_booking/models/provider_models.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _business([Map<String, dynamic> extra = const {}]) => {
  'id': 'b1',
  'businessName': 'Abebe Barber',
  'categoryId': 'barber',
  'location': 'Bole',
  'status': 'PENDING',
  'ratingAvg': 0,
  'ratingCount': 0,
  'openTime': 8,
  'closeTime': 20,
  ...extra,
};

void main() {
  test('reads how many customers the business serves at once', () {
    expect(
      ProviderBusinessModel.fromApi(_business({'capacity': 3})).capacity,
      3,
    );
  });

  test('an older server without the field means one chair', () {
    expect(ProviderBusinessModel.fromApi(_business()).capacity, 1);
  });

  test('copyWith keeps or changes it', () {
    final b = ProviderBusinessModel.fromApi(_business({'capacity': 2}));
    expect(b.copyWith().capacity, 2);
    expect(b.copyWith(capacity: 4).capacity, 4);
    expect(b.copyWith(capacity: 4) == b, isFalse);
  });
}
