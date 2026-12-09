import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/auth_models.dart';

/// Persists the auth session across app restarts.
///
/// Only tokens and non-sensitive profile fields are stored. Tokens are opaque
/// to the client — the server holds the real session.
///
/// For production, upgrade to `flutter_secure_storage` (Keychain/Keystore).
class SessionStorage {
  SessionStorage._();
  static final SessionStorage instance = SessionStorage._();

  static const _kAccess    = 'auth.access_token';
  static const _kRefresh   = 'auth.refresh_token';
  static const _kUserId    = 'auth.user_id';
  static const _kPhone     = 'auth.phone';
  static const _kRole      = 'auth.role';
  static const _kName      = 'auth.name';
  static const _kPhotoUrl  = 'auth.photo_url';
  static const _kIsNew     = 'auth.is_new_user';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _p async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  /// Returns the persisted session, or null if none exists / malformed.
  Future<AuthSession?> load() async {
    final p = await _p;
    final access  = p.getString(_kAccess);
    final refresh = p.getString(_kRefresh);
    final userId  = p.getString(_kUserId);
    final phone   = p.getString(_kPhone);
    final role    = p.getString(_kRole);

    if (access == null || refresh == null || userId == null ||
        phone == null || role == null) {
      return null;
    }

    return AuthSession(
      userId: userId,
      phoneNumber: phone,
      accountType: AccountTypeX.fromApi(role),
      displayName: p.getString(_kName),
      photoPath: p.getString(_kPhotoUrl),
      isNewUser: p.getBool(_kIsNew) ?? false,
      accessToken: access,
      refreshToken: refresh,
    );
  }

  Future<void> save(AuthSession session) async {
    final p = await _p;
    await p.setString(_kAccess,  session.accessToken ?? '');
    await p.setString(_kRefresh, session.refreshToken ?? '');
    await p.setString(_kUserId,  session.userId);
    await p.setString(_kPhone,   session.phoneNumber);
    await p.setString(_kRole,    session.accountType.apiValue);
    await p.setBool(_kIsNew,     session.isNewUser);
    if (session.displayName != null) {
      await p.setString(_kName, session.displayName!);
    } else {
      await p.remove(_kName);
    }
    if (session.photoPath != null) {
      await p.setString(_kPhotoUrl, session.photoPath!);
    } else {
      await p.remove(_kPhotoUrl);
    }
  }

  Future<void> clear() async {
    final p = await _p;
    await p.remove(_kAccess);
    await p.remove(_kRefresh);
    await p.remove(_kUserId);
    await p.remove(_kPhone);
    await p.remove(_kRole);
    await p.remove(_kName);
    await p.remove(_kPhotoUrl);
    await p.remove(_kIsNew);
  }

  /// Exposed so the client can read the access token on cold boot.
  Future<String?> readAccessToken() async {
    final p = await _p;
    return p.getString(_kAccess);
  }
}

// Keeps the analyzer from complaining about unused import when both
// jsonEncode/decode aren't needed yet — safe to remove if you use them.
// ignore: unused_element
final _ = jsonEncode;
