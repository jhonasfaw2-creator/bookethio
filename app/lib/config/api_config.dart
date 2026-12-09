import 'package:flutter/foundation.dart';

/// API configuration for BookEthio.
///
/// Base URL comes from `--dart-define=API_URL=...` at build/run time.
/// Android emulators use 10.0.2.2 to reach the host machine. Physical phones
/// must be given the host computer's LAN address with API_URL.
///
/// Run on a physical Android phone (same WiFi as your laptop):
///   flutter run --dart-define=API_URL=http://192.168.1.12:3000
///
/// Android emulator:
///   flutter run --dart-define=API_URL=http://10.0.2.2:3000
class ApiConfig {
  ApiConfig._();

  static const String _configuredUrl = String.fromEnvironment('API_URL');

  static String get baseUrl {
    if (_configuredUrl.isNotEmpty) return _configuredUrl;
    return defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:3000'
        : 'http://localhost:3000';
  }

  static const Duration timeout = Duration(seconds: 15);

  /// Photos can take a while on slow mobile data.
  static const Duration uploadTimeout = Duration(seconds: 60);
}
