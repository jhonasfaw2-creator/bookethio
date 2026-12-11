import 'package:ethio_booking/screens/share_link_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  group('slugFromLink', () {
    test('reads the app scheme and the web link', () {
      expect(slugFromLink(Uri.parse('bota://b/abebe-barber')), 'abebe-barber');
      expect(
        slugFromLink(Uri.parse('https://bota.et/b/Abebe-Barber')),
        'abebe-barber',
      );
      expect(
        slugFromLink(Uri.parse('https://x.trycloudflare.com/b/selam?ref=tg')),
        'selam',
      );
    });

    test('ignores anything else', () {
      for (final link in <String>[
        'https://bota.et/',
        'https://bota.et/legal/privacy',
        'https://bota.et/b/a/b',
        'bota://x/abebe',
        'bota://b/',
        'bota://b/bad%20slug',
        'mailto:hi@bota.et',
        'https://bota.et/b/${'x' * 61}',
      ]) {
        expect(slugFromLink(Uri.parse(link)), isNull, reason: link);
      }
    });
  });

  testWidgets('shows the QR code, copies and shares the link', (tester) async {
    String? shared;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ShareLinkScreen(
          businessName: 'Abebe Barber',
          url: 'https://bota.et/b/abebe-barber',
          onShare: (text) async => shared = text,
        ),
      ),
    );
    final qr = tester.widget<QrImageView>(find.byType(QrImageView));
    expect(qr, isNotNull);
    expect(find.text('https://bota.et/b/abebe-barber'), findsOneWidget);

    await tester.tap(find.byTooltip('Copy link'));
    await tester.pump();
    expect(copied, 'https://bota.et/b/abebe-barber');
    expect(find.text('Link copied'), findsOneWidget);

    await tester.tap(find.text('Share link'));
    await tester.pump();
    expect(shared, 'Book Abebe Barber on BOTA: https://bota.et/b/abebe-barber');
  });
}
