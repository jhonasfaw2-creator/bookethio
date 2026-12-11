import 'dart:async';
import 'dart:convert';

import 'package:ethio_booking/services/api_client.dart';
import 'package:ethio_booking/services/push_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Like FCM: `register()` answers later, on [onRegistered].
class _FakeTokens implements PushTokens {
  _FakeTokens({this.allowed = true});

  bool allowed;
  final fids = StreamController<String>.broadcast();

  @override
  Future<bool> requestPermission() async => allowed;

  @override
  Future<void> register() async {
    scheduleMicrotask(() => fids.add('fid-1'));
  }

  @override
  Stream<String> get onRegistered => fids.stream;
}

/// Records every request and answers 204, as `/me/devices` does.
({PushService push, List<http.Request> calls}) _setup(_FakeTokens tokens) {
  final calls = <http.Request>[];
  final api = ApiClient.forTesting(
    MockClient((req) async {
      calls.add(req);
      return http.Response('', 204);
    }),
  );
  api.setAccessToken('good');
  return (
    push: PushService(tokens: tokens, api: api, platform: 'android'),
    calls: calls,
  );
}

Map<String, dynamic> _body(http.Request r) =>
    jsonDecode(r.body) as Map<String, dynamic>;

/// Lets FCM's answer and the request it triggers run.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('a ready account registers this phone with the server', () async {
    final s = _setup(_FakeTokens());
    await s.push.accountReady();
    await _settle();

    expect(s.calls, hasLength(1));
    expect(s.calls.single.method, 'POST');
    expect(s.calls.single.url.path, '/me/devices');
    expect(_body(s.calls.single), {'token': 'fid-1', 'platform': 'android'});
  });

  test('nothing is sent when the person says no to notifications', () async {
    final s = _setup(_FakeTokens(allowed: false));
    await s.push.accountReady();
    await _settle();
    expect(s.calls, isEmpty);
  });

  test('a new FID is registered too, the same one only once', () async {
    final tokens = _FakeTokens();
    final s = _setup(tokens);
    await s.push.accountReady();
    await _settle();
    tokens.fids
      ..add('fid-1')
      ..add('fid-2');
    await _settle();

    expect(s.calls.map((r) => _body(r)['token']), ['fid-1', 'fid-2']);
  });

  test(
    'an FID reported before sign-in is sent once the account is ready',
    () async {
      final tokens = _FakeTokens();
      final s = _setup(tokens);
      await s.push.accountReady(); // starts listening for FIDs
      await _settle();
      await s.push.beforeSignOut();
      s.calls.clear();

      tokens.fids.add('fid-early');
      await _settle();
      expect(s.calls, isEmpty, reason: 'nobody is signed in');

      await s.push.accountReady();
      await _settle();
      expect(s.calls.map((r) => _body(r)['token']), contains('fid-early'));
    },
  );

  test('sign-out removes this phone, so the next person '
      'does not get these pushes', () async {
    final s = _setup(_FakeTokens());
    await s.push.accountReady();
    await _settle();
    await s.push.beforeSignOut();

    expect(s.calls.last.method, 'DELETE');
    expect(s.calls.last.url.path, '/me/devices');
    expect(_body(s.calls.last), {'token': 'fid-1'});
  });

  test('after sign-out a new FID is not registered', () async {
    final tokens = _FakeTokens();
    final s = _setup(tokens);
    await s.push.accountReady();
    await _settle();
    await s.push.beforeSignOut();
    tokens.fids.add('fid-2');
    await _settle();

    expect(s.calls, hasLength(2)); // the register and the removal
  });

  test('sign-out without a registered phone sends nothing', () async {
    final s = _setup(_FakeTokens(allowed: false));
    await s.push.accountReady();
    await s.push.beforeSignOut();
    expect(s.calls, isEmpty);
  });

  test('without Firebase (web, tests) push is simply off', () async {
    final push = PushService(
      api: ApiClient.forTesting(
        MockClient((_) async => fail('no request expected')),
      ),
    );
    expect(push.isAvailable, isFalse);
    await push.accountReady();
    await push.beforeSignOut();
  });
}
