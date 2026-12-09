import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/location_selector_bar.dart';

/// The customer's preferred area, kept on the phone. Home starts there.
class AreaPreference {
  AreaPreference._();
  static final AreaPreference instance = AreaPreference._();

  static const _key = 'prefs.area_id';

  Future<DeliveryArea> load() async {
    final prefs = await SharedPreferences.getInstance();
    return DeliveryArea.byId(prefs.getString(_key));
  }

  Future<void> save(DeliveryArea area) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, area.id);
  }
}
