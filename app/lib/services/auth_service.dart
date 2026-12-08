import '../models/auth_models.dart';
import 'api_client.dart';
import 'session_storage.dart';

// -----------------------------------------------------------------------------
// AUTH SERVICE — real HTTP + persisted session.
// -----------------------------------------------------------------------------
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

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
    String? photoUrl,
  }) async {
    final json = await _api.post(
      '/auth/complete-profile',
      body: {
        'phone': e164Phone,
        'accountType': accountType.apiValue,
        'name': name,
        'photoUrl': ?photoUrl,
      },
    );
    final session = AuthSession.fromApi(json);
    _session = session;
    _api.setAccessToken(session.accessToken);
    await _storage.save(session);
    return session;
  }

  Future<AuthSession?> existingSession(String e164Phone) async {
    if (_session != null && _session!.phoneNumber == e164Phone) {
      return _session;
    }
    return null;
  }

  Future<void> logout() async {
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
