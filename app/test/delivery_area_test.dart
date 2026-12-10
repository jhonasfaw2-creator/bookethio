import 'package:ethio_booking/widgets/location_selector_bar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the whole city sends no location filter', () {
    expect(DeliveryArea.all.queryValue, isNull);
  });

  test('a neighbourhood filters by its name', () {
    expect(
      const DeliveryArea(id: 'sarbet', name: 'Sarbet').queryValue,
      'Sarbet',
    );
  });
}
