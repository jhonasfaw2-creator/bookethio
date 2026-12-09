import 'package:ethio_booking/services/media_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a server path becomes a full address on the API server', () {
    expect(
      mediaUrl('/uploads/abc.webp', baseUrl: 'http://localhost:3000'),
      'http://localhost:3000/uploads/abc.webp',
    );
  });

  test('a full address is left alone; nothing stays nothing', () {
    expect(
      mediaUrl('https://cdn.example.com/a.webp', baseUrl: 'http://x'),
      'https://cdn.example.com/a.webp',
    );
    expect(mediaUrl(null, baseUrl: 'http://x'), isNull);
    expect(mediaUrl('', baseUrl: 'http://x'), isNull);
  });
}
