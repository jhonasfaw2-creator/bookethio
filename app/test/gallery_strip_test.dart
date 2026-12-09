import 'package:ethio_booking/widgets/gallery_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _show(WidgetTester tester, List<String> photos) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: GalleryStrip(photos: photos)),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('no photos, no section', (tester) async {
    await _show(tester, const []);
    expect(find.text('Photos'), findsNothing);
  });

  testWidgets('one tile per photo; tapping opens it large', (tester) async {
    await _show(tester, const ['http://x/a.webp', 'http://x/b.webp']);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.byType(GalleryTile), findsNWidgets(2));

    await tester.tap(find.byType(GalleryTile).first);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
  });
}
