import 'package:shared_preferences/shared_preferences.dart';

/// The two sides of the app for someone who owns a business.
enum AppSide { booking, business }

/// Which side a business owner used last, kept on the phone, so the app
/// opens there next time (provider home spec: "the app opens on the side
/// used last").
class SidePreference {
  SidePreference._();
  static final SidePreference instance = SidePreference._();

  static const String _key = 'prefs.app_side';

  AppSide _current = AppSide.business;

  /// The side to open on. Read [load] once before the first frame.
  AppSide get current => _current;

  Future<void> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    _current = prefs.getString(_key) == AppSide.booking.name
        ? AppSide.booking
        : AppSide.business;
  }

  Future<void> save(AppSide side) async {
    _current = side;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, side.name);
  }
}
