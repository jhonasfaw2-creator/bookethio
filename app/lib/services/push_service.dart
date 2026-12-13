import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api_client.dart';

/// A push that arrived while the app was open, or was tapped to open it.
@immutable
class PushNote {
  const PushNote({required this.title, required this.body, this.bookingId});

  final String title;
  final String body;
  final String? bookingId;

  factory PushNote.fromMessage(RemoteMessage m) => PushNote(
    title: m.notification?.title ?? '',
    body: m.notification?.body ?? '',
    bookingId: m.data['bookingId'] as String?,
  );
}

/// The phone's side of push: permission to show alerts, and its address.
/// Firebase Cloud Messaging in the app; a fake in tests.
///
/// The address is the Firebase Installation ID (FID): `register()` asks
/// FCM for it and it arrives on [onRegistered], now and whenever it
/// changes. FCM deprecated registration tokens (`getToken`) for FIDs
/// (https://firebase.google.com/docs/reference/fcm/rest/v1/projects.messages).
abstract interface class PushTokens {
  Future<bool> requestPermission();
  Future<void> register();
  Stream<String> get onRegistered;
}

class FirebasePushTokens implements PushTokens {
  @override
  Future<bool> requestPermission() async {
    // On Android 13+ this shows the system "Allow notifications?" prompt.
    final settings = await FirebaseMessaging.instance.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  final StreamController<String> _addresses =
      StreamController<String>.broadcast();
  StreamSubscription<String>? _fids;
  StreamSubscription<String>? _refreshes;

  /// Gets this phone's push address: the registration token (FCM's
  /// standard path, which the other apps on the owner's A06 use), or the
  /// installation ID if the app is ever switched to that mode. The server
  /// tells the two apart (`pushTarget`).
  @override
  Future<void> register() async {
    final FirebaseMessaging fcm = FirebaseMessaging.instance;
    _fids ??= fcm.onRegistered.listen(_addresses.add);
    try {
      // ignore: deprecated_member_use
      final String? token = await fcm.getToken();
      if (token == null) throw StateError('No push token');
      _addresses.add(token);
      // ignore: deprecated_member_use
      _refreshes ??= fcm.onTokenRefresh.listen(_addresses.add);
    } catch (e) {
      debugPrint('Push token unavailable, trying the installation ID: $e');
      await fcm.register();
    }
  }

  @override
  Stream<String> get onRegistered => _addresses.stream;
}

/// Push notifications for the signed-in account.
///
/// The server keeps each phone's FID (`/me/devices`) and pushes every
/// in-app notification to it. This registers the FID once an account is
/// ready (and again whenever FCM reports a new one), and removes it before
/// sign-out so the next person on this phone doesn't get the previous
/// person's pushes. Anything going wrong here only means no pushes: the
/// in-app notifications still work.
class PushService {
  PushService({PushTokens? tokens, ApiClient? api, String? platform})
    : _tokens = tokens,
      _api = api ?? ApiClient(),
      _platform = platform;

  static final PushService instance = PushService();

  PushTokens? _tokens;
  final ApiClient _api;
  final String? _platform;

  /// This phone's latest FID, as FCM last reported it.
  String? _fid;

  /// The FID the server has for the signed-in account.
  String? _registered;

  /// Whether an account is signed in and wants pushes.
  bool _ready = false;
  StreamSubscription<String>? _fids;

  /// A push that arrived while the app was in front.
  final ValueNotifier<PushNote?> received = ValueNotifier<PushNote?>(null);

  /// A push the person tapped to open the app.
  final ValueNotifier<PushNote?> opened = ValueNotifier<PushNote?>(null);

  bool get isAvailable => _tokens != null;

  /// Starts Firebase on Android (the only platform configured so far).
  /// Elsewhere, or if it fails, push is simply off.
  Future<void> start() async {
    if (_tokens != null) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await Firebase.initializeApp();
      _tokens = FirebasePushTokens();
      _listen();
      FirebaseMessaging.onMessage.listen(
        (m) => received.value = PushNote.fromMessage(m),
      );
      FirebaseMessaging.onMessageOpenedApp.listen(
        (m) => opened.value = PushNote.fromMessage(m),
      );
      final first = await FirebaseMessaging.instance.getInitialMessage();
      if (first != null) opened.value = PushNote.fromMessage(first);
    } catch (e) {
      debugPrint('Push is off: $e');
      _tokens = null;
    }
  }

  /// Call once an account is signed in with a name. Asks permission the
  /// first time, then registers this phone.
  Future<void> accountReady() async {
    final tokens = _tokens;
    if (tokens == null) return;
    try {
      if (!await tokens.requestPermission()) return;
      _ready = true;
      _listen();
      await tokens.register();
      // The FID may already be known (reported before sign-in); a new one
      // arrives through the listener.
      await _sync();
    } catch (e) {
      debugPrint('Could not register for push: $e');
    }
  }

  /// Call before signing out, while the login still works.
  Future<void> beforeSignOut() async {
    _ready = false;
    final fid = _registered;
    _registered = null;
    if (fid == null) return;
    try {
      await _api.delete('/me/devices', body: {'token': fid});
    } on ApiException {
      // The server also forgets addresses FCM reports as dead.
    }
  }

  void _listen() {
    _fids ??= _tokens?.onRegistered.listen((fid) {
      _fid = fid;
      unawaited(
        _sync().catchError((Object e) {
          debugPrint('Could not register for push: $e');
        }),
      );
    });
  }

  /// Tells the server this phone's FID if an account wants pushes and the
  /// server doesn't have it yet.
  Future<void> _sync() async {
    final fid = _fid;
    if (!_ready || fid == null || fid == _registered) return;
    await _api.post(
      '/me/devices',
      body: {'token': fid, 'platform': _platform ?? _currentPlatform()},
    );
    _registered = fid;
  }

  static String _currentPlatform() => switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'ios',
    _ => 'android',
  };
}
