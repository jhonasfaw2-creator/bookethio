import 'package:shared_preferences/shared_preferences.dart';

/// Local customer favorites. The current backend has no favorites endpoint.
class FavoriteStorage {
  FavoriteStorage._();
  static final FavoriteStorage instance = FavoriteStorage._();
  static const _key = 'customer.favorite_provider_ids';

  Future<Set<String>> load() async =>
      (await SharedPreferences.getInstance()).getStringList(_key)?.toSet() ??
      {};

  Future<Set<String>> toggle(String providerId) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_key)?.toSet() ?? <String>{};
    if (!ids.add(providerId)) ids.remove(providerId);
    await prefs.setStringList(_key, ids.toList());
    return ids;
  }
}
