import 'package:ethio_booking/models/auth_models.dart';
import 'package:ethio_booking/screens/auth/profile_setup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Photo uploads aren't built yet; offering a photo that never uploads
  // would send a made-up address to the server as the person's picture.
  testWidgets('sign-up does not offer a photo it cannot upload', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ProfileSetupScreen(
          phoneE164: '+251911223344',
          accountType: AccountType.customer,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('profile photo'), findsNothing);
    expect(find.byIcon(Icons.add_a_photo_outlined), findsNothing);
  });
}
