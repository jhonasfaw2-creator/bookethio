import 'package:ethio_booking/design_system/app_theme.dart';
import 'package:ethio_booking/screens/gift_screens.dart';
import 'package:ethio_booking/services/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

GiftCard _card({
  String status = 'ACTIVE',
  bool sent = true,
  double balance = 500,
}) => GiftCard(
  id: 'g1',
  businessName: 'Lulit Beauty',
  amountETB: 500,
  balanceETB: balance,
  status: status,
  recipientName: 'Selam',
  sent: sent,
  code: status == 'AWAITING_PAYMENT' ? null : 'K7MX3QPA',
  expiresAt: DateTime(2027, 12, 14),
);

class _FakeGifts implements GiftApi {
  final List<Map<String, Object?>> bought = <Map<String, Object?>>[];
  String checkStatus = 'AWAITING_PAYMENT';
  List<GiftCard> list = <GiftCard>[];
  TillGift till = const TillGift(
    code: 'K7MX3QPA',
    recipientName: 'Selam',
    amountETB: 500,
    balanceETB: 500,
    status: 'ACTIVE',
  );
  double? redeemed;

  @override
  Future<List<String>> methods() async => <String>['chapa'];

  @override
  Future<(String, String)> buy({
    required String businessId,
    required int amountETB,
    required String recipientName,
    required String recipientPhone,
    String? message,
    required String method,
  }) async {
    bought.add(<String, Object?>{
      'businessId': businessId,
      'amountETB': amountETB,
      'recipientName': recipientName,
      'recipientPhone': recipientPhone,
      'message': message,
      'method': method,
    });
    return ('g1', 'https://checkout.example/g1');
  }

  @override
  Future<GiftCard> check(String giftId) async => _card(status: checkStatus);

  @override
  Future<List<GiftCard>> mine() async => list;

  @override
  Future<TillGift> lookup(String code) async {
    if (code != till.code) {
      throw ApiException(
        statusCode: 404,
        message: 'No gift with that code here.',
      );
    }
    return till;
  }

  @override
  Future<TillGift> redeem(String code, double amountETB) async {
    redeemed = amountETB;
    return till = TillGift(
      code: code,
      recipientName: till.recipientName,
      amountETB: till.amountETB,
      balanceETB: till.balanceETB - amountETB,
      status: 'ACTIVE',
    );
  }
}

Widget _wrap(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

void main() {
  testWidgets('sending a gift pays, then shows it sent once paid', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final _FakeGifts api = _FakeGifts();
    final List<Uri> opened = <Uri>[];
    await tester.pumpWidget(
      _wrap(
        SendGiftScreen(
          businessId: 'b1',
          businessName: 'Lulit Beauty',
          api: api,
          openCheckout: (Uri u) async {
            opened.add(u);
            return true;
          },
        ),
      ),
    );

    // Nothing to pay until we know who it's for.
    await tester.tap(find.text('Pay ETB 500'));
    await tester.pump();
    expect(api.bought, isEmpty);

    await tester.tap(find.text('ETB 1,000'));
    await tester.enterText(find.byType(TextField).at(0), 'Selam');
    await tester.enterText(find.byType(TextField).at(1), '911 234 567');
    await tester.pump();
    await tester.tap(find.text('Pay ETB 1,000'));
    await tester.pump();
    await tester.pump();

    expect(api.bought.single['amountETB'], 1000);
    expect(api.bought.single['recipientPhone'], '911 234 567');
    expect(api.bought.single['message'], isNull);
    expect(opened.single.toString(), 'https://checkout.example/g1');
    expect(find.text('Waiting for the payment…'), findsOneWidget);

    api.checkStatus = 'ACTIVE';
    await tester.tap(find.text('I paid, check again'));
    await tester.pumpAndSettle();
    expect(find.text('Gift sent'), findsOneWidget);
    expect(find.textContaining('K7MX3QPA'), findsOneWidget);
  });

  testWidgets('my gifts lists sent and received with codes', (
    WidgetTester tester,
  ) async {
    final _FakeGifts api = _FakeGifts()
      ..list = <GiftCard>[
        _card(),
        _card(sent: false, balance: 200),
        _card(status: 'AWAITING_PAYMENT'),
      ];
    await tester.pumpWidget(_wrap(MyGiftsScreen(api: api)));
    await tester.pumpAndSettle();

    expect(
      find.text('To Selam · Code K7MX3QPA · Until 14 Dec 2027'),
      findsOneWidget,
    );
    expect(find.text('For you · Code K7MX3QPA · ETB 200 left'), findsOneWidget);
    expect(find.text('To Selam · Not paid'), findsOneWidget);
  });

  testWidgets('my gifts says where gifts show up when there are none', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_wrap(MyGiftsScreen(api: _FakeGifts())));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gifts you send or receive'), findsOneWidget);
  });

  testWidgets('the business looks up a code and takes some off the bill', (
    WidgetTester tester,
  ) async {
    final _FakeGifts api = _FakeGifts();
    await tester.pumpWidget(_wrap(RedeemGiftScreen(api: api)));

    await tester.enterText(find.byType(TextField), 'nope1234');
    await tester.pump();
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    expect(find.text('No gift with that code here.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'k7mx3qpa');
    await tester.pump();
    await tester.tap(find.text('Look up'));
    await tester.pumpAndSettle();
    expect(find.text('Selam · ETB 500 left'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '300');
    await tester.pump();
    await tester.tap(find.text('Use ETB 300'));
    await tester.pumpAndSettle();
    expect(api.redeemed, 300);
    expect(find.text('Selam · ETB 200 left'), findsOneWidget);
    expect(find.text('ETB 300 taken off the bill.'), findsOneWidget);
  });
}
