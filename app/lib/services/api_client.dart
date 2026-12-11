import 'dart:convert';
import 'package:flutter/foundation.dart';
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

  /// A separate client over [client], for tests.
  @visibleForTesting
  ApiClient.forTesting(http.Client client) : _http = client;

  static final ApiClient _instance = ApiClient._internal();

  final http.Client _http;

  String? _accessToken;
  String? get accessToken => _accessToken;
  void setAccessToken(String? token) => _accessToken = token;

  /// Renews the login and returns the new access token. Throws
  /// [ApiException] when the server refuses or can't be reached.
  /// Installed by `AuthService`.
  Future<String?> Function()? onRefresh;

  /// Called once when the session can't continue (renewal refused, account
  /// disabled), with the message to show.
  void Function(String message)? onSessionEnded;

  /// Only these 401s are worth a renewal.
  static const _renewable = {'TOKEN_EXPIRED', 'TOKEN_REVOKED'};

  /// The renewal in flight. With refresh-token rotation, a second parallel
  /// renewal would present a used token and end the session (RFC 9700
  /// §4.14.2), so every caller shares this one (as Supabase auth-js does).
  Future<String?>? _refreshing;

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

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
  }) => _send('DELETE', path, body: body);

  /// Sends one photo as multipart field `file` (what the backend reads).
  /// Renews an expired login like any other request.
  Future<Map<String, dynamic>> upload(
    String method,
    String path,
    List<int> bytes,
    String filename,
  ) => _send(method, path, file: (bytes: bytes, filename: filename));

  /// Sends the request. On an expired login it renews once (shared with any
  /// other request that expired at the same time) and repeats the request
  /// once. `/auth/*` requests and requests without a token are never renewed.
  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    _Upload? file,
  }) async {
    final sentToken = _accessToken;
    try {
      return await _sendOnce(
        method,
        path,
        body: body,
        extraHeaders: extraHeaders,
        file: file,
      );
    } on ApiException catch (e) {
      if (sentToken == null || path.startsWith('/auth/')) rethrow;
      if (e.statusCode == 403 && e.code == 'ACCOUNT_DISABLED') {
        _endSession(e.message);
        rethrow;
      }
      if (e.statusCode != 401 ||
          !_renewable.contains(e.code) ||
          onRefresh == null) {
        rethrow;
      }
      // Another request may already have renewed it while this one was out.
      if (_accessToken == sentToken) {
        try {
          await (_refreshing ??= onRefresh!().whenComplete(
            () => _refreshing = null,
          ));
        } on ApiException catch (r) {
          // A lost connection is not a refusal: keep the session (Supabase
          // auth-js removes it only for non-retryable errors).
          if (r.code == 'NETWORK_ERROR') rethrow;
          _endSession(r.message);
          throw _sessionEnded(r.message);
        }
      }
      if (_accessToken == null) throw _sessionEnded('Please sign in again.');
      return _sendOnce(
        method,
        path,
        body: body,
        extraHeaders: extraHeaders,
        file: file,
      );
    }
  }

  ApiException _sessionEnded(String message) =>
      ApiException(statusCode: 401, message: message, code: 'SESSION_ENDED');

  void _endSession(String message) {
    if (_accessToken == null) return; // already ended by a parallel request
    _accessToken = null;
    onSessionEnded?.call(message);
  }

  Future<Map<String, dynamic>> _sendOnce(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    _Upload? file,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    final headers = {..._headers, ...?extraHeaders};

    late http.Response res;
    try {
      if (file != null) {
        // Built fresh on every try: a multipart request can be sent once.
        final request = http.MultipartRequest(method, uri)
          ..headers.addAll(headers..remove('Content-Type'))
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              file.bytes,
              filename: file.filename,
            ),
          );
        res = await http.Response.fromStream(
          await _http.send(request).timeout(ApiConfig.uploadTimeout),
        );
      } else {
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
                .delete(
                  uri,
                  headers: headers,
                  body: body == null ? null : jsonEncode(body),
                )
                .timeout(ApiConfig.timeout);
            break;
          default:
            throw ArgumentError('Unsupported method: $method');
        }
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

/// One file for [ApiClient.upload].
typedef _Upload = ({List<int> bytes, String filename});
