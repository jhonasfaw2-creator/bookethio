import 'package:ethio_booking/design_system/widgets/glass_surface.dart';
import 'package:ethio_booking/models/customer_model.dart';
import 'package:ethio_booking/screens/help_screen.dart';
import 'package:ethio_booking/screens/you_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    GlassSurface.preferLite = false;
  });
  tearDown(() => GlassSurface.preferLite = false);

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pumpAndSettle();
  }

  const CustomerModel abebe = CustomerModel(
    name: 'Abebe',
    phone: '+251911223344',
  );

  test('phone numbers read in groups of three', () {
    expect(formatEthiopianPhone('+251911223344'), '+251 911 223 344');
    expect(formatEthiopianPhone('0911'), '0911');
  });

  testWidgets('a customer sees who they are and can list a business', (
    tester,
  ) async {
    var listed = 0;
    var edits = 0;
    await show(
      tester,
      ProfileScreen(
        customer: abebe,
        onEditProfile: () => edits++,
        onOpenBusinessDashboard: () => listed++,
      ),
    );
    expect(find.text('+251 911 223 344'), findsOneWidget);
    expect(find.text('Nothing saved yet'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.tap(find.text('List your business'));
    expect(edits, 1);
    expect(listed, 1);
  });

  testWidgets('a business owner gets the switch instead', (tester) async {
    await show(tester, const ProfileScreen(customer: abebe, isProvider: true));
    expect(find.text('Switch to your business'), findsOneWidget);
    expect(find.text('List your business'), findsNothing);
  });

  testWidgets('upcoming bookings are counted on the bookings row', (
    tester,
  ) async {
    await show(
      tester,
      const ProfileScreen(customer: abebe, upcomingBookingCount: 2),
    );
    expect(find.text('2 coming up'), findsOneWidget);
  });

  testWidgets('Reduce effects turns glass off and is remembered', (
    tester,
  ) async {
    await show(tester, const ProfileScreen(customer: abebe));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(GlassSurface.preferLite, isTrue);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('prefs.reduce_effects'), isTrue);
  });

  testWidgets('choosing Amharic tells the app to switch language', (
    tester,
  ) async {
    Locale? chosen;
    await show(
      tester,
      ProfileScreen(customer: abebe, onLocaleChanged: (l) => chosen = l),
    );
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('አማርኛ'));
    await tester.pumpAndSettle();
    expect(chosen, const Locale('am'));
  });

  testWidgets('sign out asks first', (tester) async {
    var out = 0;
    await show(tester, ProfileScreen(customer: abebe, onLogout: () => out++));
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(out, 0);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(out, 1);
  });

  testWidgets('a help answer opens under its question', (tester) async {
    await show(tester, const HelpScreen(supportEmail: null));
    expect(find.textContaining('60 days ahead'), findsNothing);
    await tester.tap(find.text('How far ahead can I book?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('60 days ahead'), findsOneWidget);
  });
}
