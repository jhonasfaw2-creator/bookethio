import 'package:shared_preferences/shared_preferences.dart';

/// Whether this phone has seen the welcome film. It plays once, on the first
/// launch; after that the app opens with the short splash (FOUNDATIONS,
/// "First launch": returning users skip the film).
class WelcomePreference {
  WelcomePreference._();
  static final WelcomePreference instance = WelcomePreference._();

  static const String _key = 'prefs.seen_welcome';

  bool _seen = false;

  bool get seen => _seen;

  /// Read once before the first frame.
  Future<void> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    _seen = prefs.getBool(_key) ?? false;
  }

  Future<void> markSeen() async {
    _seen = true;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
  }
}
