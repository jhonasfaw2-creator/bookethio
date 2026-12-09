import 'package:ethio_booking/screens/provider_photos_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Network images can't load in tests; the screen shows placeholders.
List<String> _photos(int n) => [for (var i = 0; i < n; i++) 'http://x/$i.webp'];

Future<void> _show(
  WidgetTester tester, {
  List<String> gallery = const [],
  Future<List<String>> Function()? onAdd,
  Future<List<String>> Function(String url)? onRemove,
}) async {
  // A phone in portrait, like the app runs on (the default test view is
  // 800×600 landscape, which pushes the gallery below the fold).
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: ProviderPhotosScreen(
        coverUrl: null,
        gallery: gallery,
        onChangeCover: () async => 'http://x/cover.webp',
        onAddPhoto: onAdd ?? () async => _photos(gallery.length + 1),
        onRemovePhoto: onRemove ?? (_) async => const <String>[],
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('shows how many of the 8 photos are used', (tester) async {
    await _show(tester, gallery: _photos(3));
    expect(find.text('3 of 8'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-photo')), findsOneWidget);
  });

  testWidgets('no Add button once the gallery is full', (tester) async {
    await _show(tester, gallery: _photos(8));
    expect(find.text('8 of 8'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-photo')), findsNothing);
  });

  testWidgets('adding a photo shows the new count', (tester) async {
    await _show(tester, gallery: _photos(1));
    await tester.tap(find.byKey(const ValueKey('add-photo')));
    await tester.pump();
    expect(find.text('2 of 8'), findsOneWidget);
  });

  testWidgets('removing asks first, then removes', (tester) async {
    String? removed;
    await _show(
      tester,
      gallery: _photos(2),
      onRemove: (url) async {
        removed = url;
        return _photos(1);
      },
    );
    await tester.tap(find.byKey(const ValueKey('remove-http://x/0.webp')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(removed, 'http://x/0.webp');
    expect(find.text('1 of 8'), findsOneWidget);
  });
}
