import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';

/// Thrown when the API returns a non-2xx response.
class ApiException implements Exception {
  final int statusCode;
  final String message;
  final String? code;
  final Map<String, dynamic>? details;

  ApiException({
    required this.statusCode,
    required this.message,
    this.code,
    this.details,
  });

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}

/// Lightweight HTTP client for the BookEthio API.
class ApiClient {
  /// Singleton — every service shares one instance so the access token set
  /// by [AuthService] reaches [CustomerApi], [ProviderApi], etc.
  factory ApiClient() => _instance;
  ApiClient._internal() : _http = http.Client();

  static final ApiClient _instance = ApiClient._internal();

  final http.Client _http;

  String? _accessToken;
  String? get accessToken => _accessToken;
  void setAccessToken(String? token) => _accessToken = token;

  Map<String, String> get _headers {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (_accessToken != null) {
      headers['Authorization'] = 'Bearer $_accessToken';
    }
    return headers;
  }

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) => _send('POST', path, body: body, extraHeaders: headers);

  Future<Map<String, dynamic>> put(String path, {Map<String, dynamic>? body}) =>
      _send('PUT', path, body: body);

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
  }) => _send('PATCH', path, body: body);

  Future<Map<String, dynamic>> delete(String path) => _send('DELETE', path);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    final headers = {..._headers, ...?extraHeaders};

    late http.Response res;
    try {
      switch (method) {
        case 'GET':
          res = await _http
              .get(uri, headers: headers)
              .timeout(ApiConfig.timeout);
          break;
        case 'POST':
          res = await _http
              .post(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(ApiConfig.timeout);
          break;
        case 'PUT':
          res = await _http
              .put(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(ApiConfig.timeout);
          break;
        case 'PATCH':
          res = await _http
              .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(ApiConfig.timeout);
          break;
        case 'DELETE':
          res = await _http
              .delete(uri, headers: headers)
              .timeout(ApiConfig.timeout);
          break;
        default:
          throw ArgumentError('Unsupported method: $method');
      }
    } on Exception catch (e) {
      throw ApiException(
        statusCode: 0,
        message: 'Could not reach the server. Check your connection.',
        code: 'NETWORK_ERROR',
        details: {'raw': e.toString()},
      );
    }

    Map<String, dynamic> decoded = {};
    if (res.body.isNotEmpty) {
      try {
        final parsed = jsonDecode(res.body);
        if (parsed is Map<String, dynamic>) {
          decoded = parsed;
        }
      } catch (_) {
        // Not JSON — leave empty
      }
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      return decoded;
    }

    throw ApiException(
      statusCode: res.statusCode,
      message: (decoded['error'] as String?) ?? 'Something went wrong.',
      code: decoded['code'] as String?,
      details: decoded['details'] as Map<String, dynamic>?,
    );
  }
}
