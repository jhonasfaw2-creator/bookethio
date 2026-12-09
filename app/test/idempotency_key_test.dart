import 'package:ethio_booking/services/idempotency_key.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a key is 32 lowercase hex characters', () {
    expect(newIdempotencyKey(), matches(RegExp(r'^[0-9a-f]{32}$')));
  });

  test('keys do not repeat', () {
    final keys = {for (var i = 0; i < 100; i++) newIdempotencyKey()};
    expect(keys, hasLength(100));
  });

  test('only a lost connection keeps the same key for the retry', () {
    expect(keepKeyAfter('NETWORK_ERROR'), isTrue);
    expect(keepKeyAfter('SLOT_TAKEN'), isFalse);
    expect(keepKeyAfter('SLOT_UNAVAILABLE'), isFalse);
    expect(keepKeyAfter(null), isFalse);
  });
}
