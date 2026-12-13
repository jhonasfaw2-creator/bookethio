import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/screens/provider_onboarding_screen.dart';
import 'package:ethio_booking/services/api_client.dart';
import 'package:ethio_booking/services/provider_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records what Go live sends; the deposit call can be made to fail.
class FakeApi implements ProviderApi {
  FakeApi({this.failDeposit = false});

  final bool failDeposit;
  Map<String, Object?>? created;
  bool payoutSet = false;

  @override
  Future<ProviderBusinessModel> createBusiness({
    required String businessName,
    required String categoryId,
    required String phone,
    required String location,
    String? customCategory,
    String? fullAddress,
    Map<String, double>? coords,
    String? description,
    int openTime = 8,
    int closeTime = 20,
    List<Map<String, dynamic>> services = const [],
    List<Map<String, dynamic>> workingHours = const [],
    List<Map<String, dynamic>> daysOff = const [],
  }) async {
    created = <String, Object?>{
      'name': businessName,
      'category': categoryId,
      'custom': customCategory,
      'phone': phone,
      'location': location,
      'street': fullAddress,
      'services': services,
      'hours': workingHours,
    };
    return _business;
  }

  @override
  Future<ProviderBusinessModel> updateBusiness({
    String? businessName,
    String? categoryId,
    String? phone,
    String? description,
    String? cancellationPolicy,
    String? location,
    bool? instantBooking,
    bool? acceptingBookings,
    int? capacity,
    DepositSetting? deposit,
    int? cancelWindowHours,
    Map<String, double>? coords,
  }) async {
    if (failDeposit) throw ApiException(statusCode: 500, message: 'down');
    return _business;
  }

  @override
  Future<PayoutInfo> setPayout({
    required String bankSlug,
    required String accountNumber,
    required String accountName,
  }) async {
    payoutSet = true;
    return const PayoutInfo(available: true, ready: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _business = ProviderBusinessModel(
  id: 'b',
  name: 'Abebe Barbershop',
  category: CategoryModel(
    id: 'barber',
    titleEn: 'Barber',
    titleAm: '',
    icon: Icons.content_cut,
  ),
  area: 'Bole',
  isVerified: false,
  rating: 0,
  reviewCount: 0,
  openTime: 9,
  closeTime: 19,
);

SignUpDraft draft() => SignUpDraft()
  ..kind = 'barber'
  ..name = 'Abebe Barbershop'
  ..area = 'Bole'
  ..street = 'Next to Edna Mall'
  ..phone = '0911223344'
  ..services.add(const DraftService('Haircut', 45, 350));

void main() {
  group('SignUpDraft', () {
    test('open days go to the server with Sunday as 0 and the lunch break', () {
      final d = draft()
        ..lunch = true
        ..openDays.setAll(0, <bool>[
          true,
          false,
          false,
          false,
          false,
          false,
          true,
        ]);
      final hours = d.workingHours();
      expect(hours.map((h) => h['dayOfWeek']), <int>[1, 0]);
      expect(hours.first['openTime'], '09:00');
      expect(hours.first['breakStart'], '12:30');
    });

    test('hours that do not make sense are named', () {
      final d = draft()..closes = const TimeOfDay(hour: 8, minute: 0);
      expect(d.hoursProblem, 'Closing must be after opening.');
      d
        ..closes = const TimeOfDay(hour: 19, minute: 0)
        ..lunch = true
        ..lunchFrom = const TimeOfDay(hour: 20, minute: 0);
      expect(d.hoursProblem, contains('lunch'));
      d.openDays.fillRange(0, 7, false);
      expect(d.hoursProblem, 'Pick at least one open day.');
    });

    test('what a premium service includes is split and tidied', () {
      expect(splitIncluded('hot towel,  head massage\n, '), <String>[
        'Hot towel',
        'Head massage',
      ]);
      const s = DraftService('Royal shave', 60, 900);
      expect(s.toApi()['isPremium'], isFalse);
      expect(s.toApi()['included'], isEmpty);
    });

    test('another area is used as typed', () {
      final d = draft()
        ..area = ''
        ..otherArea = '  Ayat ';
      expect(d.location, 'Ayat');
    });
  });

  testWidgets('Other asks what the business does before Next', (tester) async {
    tester.view.physicalSize = const Size(430, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: ProviderOnboardingScreen()),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Other'));
    await tester.pump();
    expect(find.text('What do you do?'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('What kind of business is it?'), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, 'Tailor');
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Where can customers find you?'), findsOneWidget);
  });

  group('Sign-up screens', () {
    testWidgets('Next waits for a kind of business', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ProviderOnboardingScreen()),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Tell us about your business'), findsOneWidget);
      await tester.tap(find.text('Start'));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('What kind of business is it?'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('What kind of business is it?'), findsOneWidget);

      await tester.tap(find.text('Barber'));
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Where can customers find you?'), findsOneWidget);
    });

    testWidgets('Go live sends the business, then names what failed', (
      tester,
    ) async {
      final api = FakeApi(failDeposit: true);
      await tester.pumpWidget(
        MaterialApp(
          home: GoLiveScreen(draft: draft(), onDone: () async {}, api: api),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));

      expect(api.created!['category'], 'barber');
      expect(api.created!['custom'], isNull);
      expect(api.created!['phone'], '+251911223344');
      expect(api.created!['location'], 'Bole');
      expect(api.created!['street'], 'Next to Edna Mall');
      expect(api.payoutSet, isFalse);
      expect(find.text("You're on BOTA"), findsOneWidget);
      expect(find.textContaining('Business › Payout'), findsOneWidget);
      expect(find.textContaining('the deposit'), findsOneWidget);
    });
  });
}
