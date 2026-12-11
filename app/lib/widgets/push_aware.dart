import 'package:flutter/material.dart';

import '../services/push_service.dart';

export '../services/push_service.dart' show PushNote;

/// Lets a home shell react to push notifications: one that arrives while
/// the app is open shows a short message and refreshes what is on screen;
/// one the person tapped opens their notifications.
mixin PushAware<T extends StatefulWidget> on State<T> {
  PushService get push => PushService.instance;

  /// Reload whatever a new notification could have changed.
  void onPushReceived(PushNote note);

  /// The person tapped a push to get here.
  void onPushOpened(PushNote note);

  @override
  void initState() {
    super.initState();
    push.received.addListener(_received);
    push.opened.addListener(_opened);
    // A tap that launched the app may have arrived before this screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _opened());
  }

  @override
  void dispose() {
    push.received.removeListener(_received);
    push.opened.removeListener(_opened);
    super.dispose();
  }

  void _received() {
    final note = push.received.value;
    if (note == null || !mounted) return;
    push.received.value = null;
    final text = [note.title, note.body].where((s) => s.isNotEmpty).join(' · ');
    if (text.isNotEmpty) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(text)));
    }
    onPushReceived(note);
  }

  void _opened() {
    final note = push.opened.value;
    if (note == null || !mounted) return;
    push.opened.value = null;
    onPushOpened(note);
  }
}
