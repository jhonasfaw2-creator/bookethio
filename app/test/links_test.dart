import 'package:ethio_booking/services/links.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a phone link keeps only + and digits', () {
    expect(phoneUri('+251 911 23-45 67').toString(), 'tel:+251911234567');
  });

  test('an address opens a Google Maps search (Maps URLs, api=1)', () {
    expect(
      mapsUri('Bole, Addis Ababa').toString(),
      'https://www.google.com/maps/search/?api=1&query=Bole%2C+Addis+Ababa',
    );
  });

  test('an email link carries its subject', () {
    expect(
      emailUri('help@example.com', subject: 'Help with BookEthio').toString(),
      'mailto:help@example.com?subject=Help%20with%20BookEthio',
    );
  });

  test(
    'legal pages are served by the backend, so the stores can link the same page',
    () {
      expect(
        legalUri('privacy', baseUrl: 'https://api.example.com').toString(),
        'https://api.example.com/legal/privacy',
      );
    },
  );
}
