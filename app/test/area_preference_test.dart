import 'package:ethio_booking/services/area_preference.dart';
import 'package:ethio_booking/widgets/location_selector_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('nothing chosen yet means the whole city', () async {
    expect((await AreaPreference.instance.load()).id, DeliveryArea.all.id);
  });

  test('a chosen area is remembered', () async {
    await AreaPreference.instance.save(DeliveryArea.byId('sarbet'));
    expect((await AreaPreference.instance.load()).name, 'Sarbet');
  });

  test(
    'an area this app version no longer offers falls back to the whole city',
    () async {
      SharedPreferences.setMockInitialValues({'prefs.area_id': 'atlantis'});
      expect((await AreaPreference.instance.load()).id, DeliveryArea.all.id);
    },
  );
}
