import 'dart:async';
import 'dart:convert';

import 'package:ethio_booking/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(int status, Map<String, dynamic> body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response _expired() =>
    _json(401, {'error': 'Your session has expired.', 'code': 'TOKEN_EXPIRED'});

/// A client whose server accepts only `good` and answers `/me` with `{ok: true}`.
ApiClient _client(
  List<String> seenTokens, {
  http.Response Function(http.Request)? other,
}) {
  final api = ApiClient.forTesting(
    MockClient((req) async {
      seenTokens.add(req.headers['Authorization'] ?? '');
      if (other != null) return other(req);
      return req.headers['Authorization'] == 'Bearer good'
          ? _json(200, {'ok': true})
          : _expired();
    }),
  );
  api.setAccessToken('old');
  return api;
}

void main() {
  test(
    'an expired token is renewed once and the request repeated with the new one',
    () async {
      final seen = <String>[];
      final api = _client(seen);
      var refreshes = 0;
      api.onRefresh = () async {
        refreshes++;
        api.setAccessToken('good');
        return 'good';
      };

      expect(await api.get('/me'), {'ok': true});
      expect(refreshes, 1);
      expect(seen, ['Bearer old', 'Bearer good']);
    },
  );

  test('requests that expire at the same time share one renewal', () async {
    final api = _client([]);
    var refreshes = 0;
    final gate = Completer<void>();
    api.onRefresh = () async {
      refreshes++;
      await gate.future;
      api.setAccessToken('good');
      return 'good';
    };

    final all = Future.wait([api.get('/a'), api.get('/b'), api.get('/c')]);
    await Future<void>.delayed(Duration.zero);
    gate.complete();
    expect(await all, hasLength(3));
    expect(refreshes, 1);
  });

  test('a refused renewal ends the session once and reports it', () async {
    final api = _client([]);
    final ended = <String>[];
    api.onRefresh = () async => throw ApiException(
      statusCode: 401,
      message: 'Please sign in again.',
      code: 'REFRESH_REUSED',
    );
    api.onSessionEnded = ended.add;

    await expectLater(
      Future.wait([api.get('/a'), api.get('/b')]),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'SESSION_ENDED'),
      ),
    );
    expect(ended, ['Please sign in again.']);
    expect(api.accessToken, isNull);
  });

  test('a renewal lost to the network keeps the session', () async {
    final api = _client([]);
    final ended = <String>[];
    api.onRefresh = () async => throw ApiException(
      statusCode: 0,
      message: 'Could not reach the server.',
      code: 'NETWORK_ERROR',
    );
    api.onSessionEnded = ended.add;

    await expectLater(
      api.get('/me'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'NETWORK_ERROR'),
      ),
    );
    expect(ended, isEmpty);
    expect(api.accessToken, 'old');
  });

  test(
    'a repeated request that fails again is not renewed a second time',
    () async {
      final api = _client([], other: (_) => _expired());
      var refreshes = 0;
      api.onRefresh = () async {
        refreshes++;
        api.setAccessToken('newer');
        return 'newer';
      };

      await expectLater(api.get('/me'), throwsA(isA<ApiException>()));
      expect(refreshes, 1);
    },
  );

  test('a disabled account is signed out without trying to renew', () async {
    final api = _client(
      [],
      other: (_) => _json(403, {
        'error': 'This account has been disabled.',
        'code': 'ACCOUNT_DISABLED',
      }),
    );
    var refreshes = 0;
    final ended = <String>[];
    api.onRefresh = () async {
      refreshes++;
      return 'good';
    };
    api.onSessionEnded = ended.add;

    await expectLater(api.get('/me'), throwsA(isA<ApiException>()));
    expect(refreshes, 0);
    expect(ended, ['This account has been disabled.']);
  });

  test(
    'sign-in requests and requests without a token are never renewed',
    () async {
      final api = _client([]);
      var refreshes = 0;
      api.onRefresh = () async {
        refreshes++;
        return 'good';
      };

      await expectLater(
        api.post('/auth/refresh'),
        throwsA(isA<ApiException>()),
      );
      api.setAccessToken(null);
      await expectLater(api.get('/me'), throwsA(isA<ApiException>()));
      expect(refreshes, 0);
    },
  );
}
