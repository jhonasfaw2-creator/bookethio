import 'package:ethio_booking/design_system/widgets/grouped_fields.dart';
import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/screens/provider_payments_screen.dart';
import 'package:ethio_booking/services/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ProviderBusinessModel _business({
  DepositSetting deposit = const DepositSetting.percent(10),
  int window = 24,
}) => ProviderBusinessModel(
  id: 'b1',
  name: 'Abel Barber',
  category: const CategoryModel(
    id: 'hair',
    titleEn: 'Hair',
    titleAm: '',
    icon: Icons.content_cut,
  ),
  area: 'Bole',
  isVerified: false,
  rating: 0,
  reviewCount: 0,
  openTime: 8,
  closeTime: 20,
  deposit: deposit,
  cancelWindowHours: window,
);

void main() {
  group('deposit preview matches the server (deposit.test.ts cases)', () {
    test('percent, fixed and full', () {
      expect(const DepositSetting.percent(20).depositFor(1000), 200);
      expect(const DepositSetting.percent(10).depositFor(300), 50);
      expect(const DepositSetting.fixed(60).depositFor(2000), 200);
      expect(const DepositSetting.fixed(150).depositFor(1000), 150);
      expect(const DepositSetting.full().depositFor(750), 750);
    });

    test('never above the price, whole birr, nothing for free', () {
      expect(const DepositSetting.percent(10).depositFor(30), 30);
      expect(const DepositSetting.fixed(500).depositFor(100), 100);
      expect(const DepositSetting.percent(15).depositFor(999), 150);
      expect(const DepositSetting.full().depositFor(0), 0);
      // No floating-point surprise: 10% of 150 is the ETB 50 floor, not 16.
      expect(const DepositSetting.percent(10).depositFor(150), 50);
      expect(const DepositSetting.percent(10).depositFor(1500), 150);
    });

    test('reads and writes the API shape', () {
      for (final d in const <DepositSetting>[
        DepositSetting.percent(25),
        DepositSetting.fixed(100),
        DepositSetting.full(),
      ]) {
        expect(DepositSetting.fromApi(d.toApi()), d);
      }
    });
  });

  group('payments screen', () {
    Future<_Fake> open(
      WidgetTester tester, {
      PayoutInfo? payout,
      ProviderBusinessModel? business,
    }) async {
      tester.view.physicalSize = const Size(1080, 4800);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final fake = _Fake(
        payout ?? const PayoutInfo(available: true, ready: false),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ProviderPaymentsScreen(
            business: business ?? _business(),
            examplePriceETB: 300,
            payments: fake,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return fake;
    }

    testWidgets('shows what customers pay and saves a new deposit', (
      WidgetTester tester,
    ) async {
      final fake = await open(tester);
      expect(_example('ETB 50 now'), findsOneWidget);
      await tester.enterText(_payoutField(0), '30');
      await tester.pump();
      expect(_example('ETB 90 now'), findsOneWidget);

      await tester.tap(find.text('Save deposit settings'));
      await tester.pumpAndSettle();
      expect(fake.savedDeposit, const DepositSetting.percent(30));
      expect(fake.savedWindow, 24);
      expect(find.text('Deposit settings saved.'), findsOneWidget);
    });

    testWidgets('refuses a percent below the minimum', (
      WidgetTester tester,
    ) async {
      final fake = await open(tester);
      await tester.enterText(_payoutField(0), '5');
      await tester.tap(find.text('Save deposit settings'));
      await tester.pumpAndSettle();
      expect(find.text('Use 10 to 100 percent.'), findsOneWidget);
      expect(fake.savedDeposit, isNull);
    });

    testWidgets('full price needs no number', (WidgetTester tester) async {
      final fake = await open(tester);
      await tester.tap(find.text('Full price'));
      await tester.pump();
      expect(_example('ETB 300 now'), findsOneWidget);
      await tester.tap(find.text('Save deposit settings'));
      await tester.pumpAndSettle();
      expect(fake.savedDeposit, const DepositSetting.full());
    });

    testWidgets('adds a payout account; the number is not shown back', (
      WidgetTester tester,
    ) async {
      final fake = await open(tester);
      expect(find.textContaining('Not set yet'), findsOneWidget);
      await tester.tap(find.text('Where your money goes'));
      await tester.pumpAndSettle();

      // Save waits until a wallet or bank is chosen.
      expect(find.text('Phone number'), findsNothing);

      // The only wallet is chosen at once.
      await tester.tap(find.text('Mobile wallet'));
      await tester.pumpAndSettle();
      expect(find.text('Phone number'), findsOneWidget);
      await tester.enterText(_sheetField(0), '0911000000');
      await tester.enterText(_sheetField(1), 'Abel Tesfaye');
      await tester.tap(find.text('Save payout account'));
      await tester.pumpAndSettle();
      expect(fake.savedAccount, ('telebirr', '0911000000', 'Abel Tesfaye'));
      expect(find.text('Telebirr ····0000'), findsOneWidget);
      expect(find.textContaining('0911000000'), findsNothing);
    });

    testWidgets('shows why the payment company refused an account', (
      WidgetTester tester,
    ) async {
      final fake = await open(tester)
        ..refuse = true;
      await tester.tap(find.text('Where your money goes'));
      await tester.pumpAndSettle();
      // Bank account opens the searchable list.
      await tester.tap(find.text('Bank account'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Search banks'),
        'cb',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('CBE'));
      await tester.pumpAndSettle();
      expect(find.text('Account number'), findsOneWidget);
      await tester.enterText(_sheetField(0), '1000123456');
      await tester.enterText(_sheetField(1), 'Abel');
      await tester.tap(find.text('Save payout account'));
      await tester.pumpAndSettle();
      expect(fake.savedAccount, isNull);
      expect(
        find.textContaining('did not accept this account'),
        findsOneWidget,
      );
    });

    testWidgets('before online payments are on, says so', (
      WidgetTester tester,
    ) async {
      await open(
        tester,
        payout: const PayoutInfo(available: false, ready: false),
      );
      expect(
        find.textContaining('once online payments are on'),
        findsOneWidget,
      );
      expect(find.text('Save payout account'), findsNothing);
    });
  });
}

class _Fake implements BusinessPayments {
  _Fake(this.payout);

  PayoutInfo payout;
  DepositSetting? savedDeposit;
  int? savedWindow;
  (String, String, String)? savedAccount;
  bool refuse = false;

  @override
  Future<ProviderBusinessModel> saveDeposit(
    DepositSetting deposit,
    int cancelWindowHours,
  ) async {
    savedDeposit = deposit;
    savedWindow = cancelWindowHours;
    return _business(deposit: deposit, window: cancelWindowHours);
  }

  @override
  Future<PayoutInfo> loadPayout() async => payout;

  @override
  Future<List<PayoutBank>> loadBanks() async => const <PayoutBank>[
    PayoutBank(slug: 'cbe', name: 'CBE', type: 'bank'),
    PayoutBank(slug: 'telebirr', name: 'Telebirr', type: 'mobile_money'),
  ];

  @override
  Future<PayoutInfo> savePayout({
    required String bankSlug,
    required String accountNumber,
    required String accountName,
  }) async {
    if (refuse) {
      throw ApiException(
        statusCode: 400,
        code: 'PAYOUT_ACCOUNT_REJECTED',
        message:
            'The payment company did not accept this account. Check the number and name.',
      );
    }
    savedAccount = (bankSlug, accountNumber, accountName);
    return payout = PayoutInfo(
      available: true,
      ready: true,
      bankSlug: bankSlug,
      bankName: bankSlug == 'telebirr' ? 'Telebirr' : 'CBE',
      accountName: accountName,
      accountNumberEnd: accountNumber.substring(accountNumber.length - 4),
    );
  }
}

Finder _payoutField(int i) => find
    .descendant(
      of: find.byType(GroupedFields),
      matching: find.byType(TextField),
    )
    .at(i);

Finder _example(String part) => find.byWidgetPredicate(
  (Widget w) => w is RichText && w.text.toPlainText().contains(part),
);

Finder _sheetField(int i) => find
    .descendant(of: find.byType(PayoutSheet), matching: find.byType(TextField))
    .at(i);
