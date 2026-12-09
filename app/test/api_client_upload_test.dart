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

void main() {
  test('sends the photo as multipart field "file" with the login', () async {
    late http.Request seen;
    final api = ApiClient.forTesting(
      MockClient((req) async {
        seen = req;
        return _json(200, {'ok': true});
      }),
    )..setAccessToken('good');

    final res = await api.upload('PUT', '/me/photo', [1, 2, 3], 'me.jpg');

    expect(res, {'ok': true});
    expect(seen.method, 'PUT');
    expect(seen.url.path, '/me/photo');
    expect(seen.headers['Authorization'], 'Bearer good');
    expect(seen.headers['content-type'], startsWith('multipart/form-data'));
    expect(seen.body, contains('name="file"; filename="me.jpg"'));
  });

  test('an expired login is renewed and the photo sent again', () async {
    final tokens = <String?>[];
    final api = ApiClient.forTesting(
      MockClient((req) async {
        tokens.add(req.headers['Authorization']);
        return req.headers['Authorization'] == 'Bearer good'
            ? _json(200, {'ok': true})
            : _json(401, {'error': 'expired', 'code': 'TOKEN_EXPIRED'});
      }),
    )..setAccessToken('old');
    api.onRefresh = () async {
      api.setAccessToken('good');
      return 'good';
    };

    expect(await api.upload('POST', '/providers/me/gallery', [9], 'a.jpg'), {
      'ok': true,
    });
    expect(tokens, ['Bearer old', 'Bearer good']);
  });

  test("the server's refusal reaches the caller", () async {
    final api = ApiClient.forTesting(
      MockClient(
        (_) async => _json(400, {
          'error': 'That file is not a photo we can use.',
          'code': 'INVALID_IMAGE',
        }),
      ),
    )..setAccessToken('good');
    expect(
      () => api.upload('PUT', '/me/photo', [0], 'x.jpg'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'INVALID_IMAGE'),
      ),
    );
  });
}
