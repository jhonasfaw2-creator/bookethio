import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/auth_models.dart';
import 'api_client.dart';
import 'media_url.dart';
import 'session_storage.dart';
import 'push_service.dart';

// -----------------------------------------------------------------------------
// AUTH SERVICE — real HTTP + persisted session.
// -----------------------------------------------------------------------------
class AuthService {
  AuthService._() {
    _api.onRefresh = refreshSession;
    _api.onSessionEnded = _endSession;
  }
  static final AuthService instance = AuthService._();

  /// Set to a message when the session ends on its own (login refused or
  /// account disabled). The app listens and returns to the welcome screen.
  final ValueNotifier<String?> sessionEnded = ValueNotifier<String?>(null);

  final ApiClient _api = ApiClient();
  final SessionStorage _storage = SessionStorage.instance;

  AuthSession? _session;
  AuthSession? get session => _session;
  bool get isSignedIn => _session != null;

  /// Loads any persisted session and primes the API client's auth header.
  /// Call once at app startup, before the first frame.
  Future<AuthSession?> restoreSession() async {
    final stored = await _storage.load();
    if (stored == null) return null;

    _session = stored;
    _api.setAccessToken(stored.accessToken);
    return stored;
  }

  static String? normalizeEthiopianPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^\d]'), '');

    if (digits.length == 9 &&
        (digits.startsWith('9') || digits.startsWith('7'))) {
      return '+251$digits';
    }
    if (digits.length == 10 &&
        (digits.startsWith('09') || digits.startsWith('07'))) {
      return '+251${digits.substring(1)}';
    }
    if (digits.length == 12 && digits.startsWith('251')) {
      return '+$digits';
    }
    return null;
  }

  Future<bool> sendOtp(String e164Phone) async {
    final json = await _api.post('/auth/otp/send', body: {'phone': e164Phone});
    return json['delivery'] == 'mock';
  }

  Future<AuthSession> verifyOtpRaw({
    required String e164Phone,
    required String code,
  }) async {
    final json = await _api.post(
      '/auth/otp/verify',
      body: {'phone': e164Phone, 'code': code},
    );
    final session = AuthSession.fromApi(json);
    _session = session;
    _api.setAccessToken(session.accessToken);
    await _storage.save(session);
    // A returning account is ready now; a new one once it has a name.
    if (!session.isNewUser) unawaited(PushService.instance.accountReady());
    return session;
  }

  Future<OtpVerifyResult> verifyOtp({
    required String e164Phone,
    required String code,
  }) async {
    try {
      await verifyOtpRaw(e164Phone: e164Phone, code: code);
      return const OtpVerifyResult.ok();
    } on ApiException catch (e) {
      switch (e.code) {
        case 'OTP_INVALID':
        case 'OTP_MAX_ATTEMPTS':
          return const OtpVerifyResult.invalid();
        case 'OTP_EXPIRED':
        case 'OTP_NONE':
          return const OtpVerifyResult.expired();
        case 'OTP_COOLDOWN':
          return OtpVerifyResult(
            success: false,
            errorMessage: e.message,
            errorKind: OtpErrorKind.cooldown,
          );
        case 'NETWORK_ERROR':
          return const OtpVerifyResult.networkError();
        default:
          return OtpVerifyResult(
            success: false,
            errorMessage: e.message,
            errorKind: OtpErrorKind.network,
          );
      }
    }
  }

  Future<AuthSession> completeProfile({
    required String e164Phone,
    required AccountType accountType,
    required String name,
  }) async {
    final json = await _api.post(
      '/auth/complete-profile',
      body: {
        'phone': e164Phone,
        'accountType': accountType.apiValue,
        'name': name,
      },
    );
    final session = AuthSession.fromApi(json);
    _session = session;
    _api.setAccessToken(session.accessToken);
    await _storage.save(session);
    // A returning account is ready now; a new one once it has a name.
    if (!session.isNewUser) unawaited(PushService.instance.accountReady());
    return session;
  }

  /// Changes the signed-in person's name (2–60 characters). The server's
  /// complete-profile call updates a returning user and keeps their role.
  Future<AuthSession> updateName(String name) {
    final current = _requireSession();
    return completeProfile(
      e164Phone: current.phoneNumber,
      accountType: current.accountType,
      name: name.trim(),
    );
  }

  /// Turns a customer account into a provider account, so the same person
  /// can run a business and still book (as Airbnb does with "Switch to
  /// hosting"). The server allows only CUSTOMER → PROVIDER.
  Future<AuthSession> becomeProvider() {
    final current = _requireSession();
    return completeProfile(
      e164Phone: current.phoneNumber,
      accountType: AccountType.provider,
      name: current.displayName ?? '',
    );
  }

  /// Sets the profile photo. The server keeps a small copy without camera
  /// data and replaces the old one.
  Future<AuthSession> setPhoto(List<int> bytes, String filename) async {
    final current = _requireSession();
    final json = await _api.upload('PUT', '/me/photo', bytes, filename);
    return _applyUser(current, json);
  }

  Future<AuthSession> removePhoto() async {
    final current = _requireSession();
    return _applyUser(current, await _api.delete('/me/photo'));
  }

  /// Stores the server's view of the user (the `{ user }` answer) in the
  /// session; tokens are unchanged.
  Future<AuthSession> _applyUser(
    AuthSession current,
    Map<String, dynamic> json,
  ) async {
    final user = json['user'] as Map<String, dynamic>;
    final next = current.copyWith(
      photoPath: mediaUrl(user['photoUrl'] as String?),
      clearPhoto: user['photoUrl'] == null,
    );
    _session = next;
    await _storage.save(next);
    return next;
  }

  AuthSession _requireSession() {
    final current = _session;
    if (current == null) {
      throw ApiException(
        statusCode: 401,
        message: 'Please sign in again.',
        code: 'NO_SESSION',
      );
    }
    return current;
  }

  Future<AuthSession?> existingSession(String e164Phone) async {
    if (_session != null && _session!.phoneNumber == e164Phone) {
      return _session;
    }
    return null;
  }

  /// Trades the refresh token for new tokens (each refresh token works once)
  /// and returns the new access token. Called by [ApiClient] when a login
  /// expires; throws [ApiException] if the server refuses.
  Future<String?> refreshSession() async {
    final current = _session;
    final refresh = current?.refreshToken;
    if (current == null || refresh == null) {
      throw ApiException(
        statusCode: 401,
        message: 'Please sign in again.',
        code: 'NO_SESSION',
      );
    }
    final json = await _api.post(
      '/auth/refresh',
      body: {'refreshToken': refresh},
    );
    final session = AuthSession.fromApi(json);
    _session = session;
    _api.setAccessToken(session.accessToken);
    await _storage.save(session);
    return session.accessToken;
  }

  Future<void> _endSession(String message) async {
    if (_session == null) return;
    _session = null;
    await _storage.clear();
    sessionEnded.value = message;
  }

  /// Deletes the account on the server, then forgets it here. Throws
  /// [ApiException] if the server refuses; the session stays in that case.
  Future<void> deleteAccount() async {
    await _api.delete('/auth/account');
    _session = null;
    _api.setAccessToken(null);
    await _storage.clear();
  }

  Future<void> logout() async {
    await PushService.instance.beforeSignOut();
    final refresh = _session?.refreshToken;
    if (refresh != null) {
      try {
        await _api.post('/auth/logout', body: {'refreshToken': refresh});
      } on ApiException {
        // Ignore — logout is idempotent
      }
    }
    _session = null;
    _api.setAccessToken(null);
    await _storage.clear();
  }
}
