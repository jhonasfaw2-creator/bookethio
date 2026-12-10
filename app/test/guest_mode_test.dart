import 'package:ethio_booking/models/customer_model.dart';
import 'package:ethio_booking/screens/tab_screens.dart';
import 'package:ethio_booking/widgets/sign_in_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('the prompt\'s button signs in', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SignInPrompt(
            title: 'Your bookings live here',
            message: 'Sign in to see them.',
            onSignIn: () => taps++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Sign in or sign up'));
    expect(taps, 1);
  });

  testWidgets('a guest\'s You tab offers sign-in, not account actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var signIns = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          onSignIn: () => signIns++,
          onLogout: () {},
          onDeleteAccount: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign in to book'), findsOneWidget);
    expect(find.text('Log out'), findsNothing);
    expect(find.text('Delete account'), findsNothing);
    expect(find.text('Booking history'), findsNothing);
    expect(find.text('Hanna'), findsNothing);
    // What works without an account is still there.
    expect(find.text('Privacy Policy'), findsOneWidget);
    await tester.tap(find.text('Sign in or sign up'));
    expect(signIns, 1);
  });

  testWidgets('a signed-in customer sees their own name and account actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          customer: const CustomerModel(name: 'Abebe', phone: '+251911223344'),
          onLogout: () {},
          onDeleteAccount: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Abebe'), findsOneWidget);
    expect(find.text('Sign in to book'), findsNothing);
    expect(find.text('Log out'), findsOneWidget);
    expect(find.text('Booking history'), findsOneWidget);
  });
}
