import 'package:shared_preferences/shared_preferences.dart';

import '../design_system/widgets/glass_surface.dart';

/// "Reduce effects" on the You tab: plain frosted bars instead of live glass
/// blur, for phones where the blur costs frames. Flutter measured a
/// `BackdropFilter` at about 29 ms a frame on an old phone (FOUNDATIONS,
/// "Budget Android phones"), so this is a real saving, not a cosmetic one.
class EffectsPreference {
  EffectsPreference._();
  static final EffectsPreference instance = EffectsPreference._();

  static const String _key = 'prefs.reduce_effects';

  bool get reduced => GlassSurface.preferLite;

  /// Read once before the first frame.
  Future<void> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    GlassSurface.preferLite = prefs.getBool(_key) ?? false;
  }

  Future<void> save(bool reduced) async {
    GlassSurface.preferLite = reduced;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, reduced);
  }
}
