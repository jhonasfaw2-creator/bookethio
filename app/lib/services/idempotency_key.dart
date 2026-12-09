import 'dart:math';

final Random _random = Random.secure();

/// A fresh random key for one attempt at a request that must not happen
/// twice (a booking now, a payment later). The server answers a repeat of
/// the same key with the first result instead of doing the work again.
/// See docs/ENGINEERING-PRINCIPLES.md, decision 3.
String newIdempotencyKey() {
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < 16; i++) {
    out.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

/// Whether a retry after this error should reuse the same key.
///
/// Only when the connection was lost: the server may have booked it, and the
/// same key gets that booking back. Any real answer from the server means the
/// attempt is over, so the next try is a new attempt with a new key.
bool keepKeyAfter(String? errorCode) => errorCode == 'NETWORK_ERROR';
