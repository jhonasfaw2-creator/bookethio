import 'package:ethio_booking/models/admin_payments.dart';
import 'package:ethio_booking/models/booking_models.dart';
import 'package:ethio_booking/screens/admin/admin_payments_screen.dart';
import 'package:ethio_booking/screens/tab_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _now = DateTime.utc(2026, 12, 10, 8);

CustomerBookingModel _noShow({String? dispute, bool canDispute = true}) =>
    CustomerBookingModel.fromApi(<String, dynamic>{
      'id': 'b1',
      'reference': 'BE-7KQ2MX',
      'status': 'cancelled',
      'scheduledAt': '2026-12-10T07:00:00.000Z',
      'priceETB': 150,
      'provider': <String, dynamic>{
        'id': 'p1',
        'name': 'Abebe Barber',
        'location': 'Bole',
      },
      'service': <String, dynamic>{
        'id': 's1',
        'name': 'Haircut',
        'durationMinutes': 30,
      },
      'deposit': <String, dynamic>{
        'amountETB': 50,
        'payAtBusinessETB': 100,
        'payBy': null,
        'paid': true,
        'freeCancelUntil': '2026-12-09T07:00:00.000Z',
        'canMove': false,
        'refund': null,
        'noShow': <String, dynamic>{
          'disputeBy': '2026-12-11T07:16:00.000Z',
          'canDispute': canDispute,
          'dispute': dispute,
        },
      },
    });

final _dispute = AdminDispute(
  id: 'd1',
  bookingReference: 'BE-7KQ2MX',
  businessName: 'Abebe Barber',
  businessPhone: '+251911223344',
  customerName: 'Sara',
  customerPhone: '+251922000000',
  serviceName: 'Haircut',
  scheduledAt: DateTime.utc(2026, 12, 10, 7),
  depositETB: 50,
  reason: 'I was there, it was closed',
  status: 'OPEN',
  createdAt: DateTime.utc(2026, 12, 10, 8),
);

class _FakeSource implements AdminPaymentsSource {
  final calls = <String>[];
  List<AdminDispute> disputes = [];
  List<AdminRefund> refunds = [];
  List<OwedBusiness> owing = [];

  @override
  Future<List<AdminDispute>> openDisputes() async => disputes;
  @override
  Future<List<AdminRefund>> failedRefunds() async => refunds;
  @override
  Future<List<OwedBusiness>> owed() async => owing;
  @override
  Future<List<AdminPayment>> payments({String? query}) async => [];
  @override
  Future<void> retryRefund(String id) async => calls.add('retry $id');
  @override
  Future<void> resolveRefund(String id, String note) async =>
      calls.add('resolve $id $note');
  @override
  Future<void> decideDispute(
    String id, {
    required bool refund,
    required String note,
  }) async {
    calls.add('decide $id $refund $note');
    disputes = [];
  }

  @override
  Future<void> recordPayout({
    required String businessId,
    required double amountETB,
    required String reference,
    String? note,
  }) async => calls.add('payout $businessId $amountETB $reference');
}

void main() {
  group('customer: no-show', () {
    test('a paid no-show can be disputed until the day is over', () {
      final b = _noShow();
      expect(b.canDispute, isTrue);
      expect(
        depositSummary(b, _now),
        startsWith('Marked as a no-show, so the business keeps the ETB 50'),
      );
      expect(
        depositSummary(b, DateTime.utc(2026, 12, 11, 8)),
        'Marked as a no-show. The business kept the ETB 50 deposit.',
      );
    });

    test('shows how the dispute is going', () {
      final open = _noShow(dispute: 'open', canDispute: false);
      expect(open.canDispute, isFalse);
      expect(depositSummary(open, _now), contains('looking at your dispute'));
      expect(
        depositSummary(_noShow(dispute: 'rejected', canDispute: false), _now),
        contains('no-show stands'),
      );
    });

    testWidgets('the dispute dialog needs a reason', (tester) async {
      String? sent;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                sent = await showDialog<String>(
                  context: context,
                  builder: (_) => DisputeDialog(booking: _noShow()),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final send = find.widgetWithText(FilledButton, 'Send dispute');
      expect(tester.widget<FilledButton>(send).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '  I came at 10:05  ');
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(sent, 'I came at 10:05');
    });
  });

  group('admin models', () {
    test('owed business with and without a payout account', () {
      final b = OwedBusiness.fromApi(<String, dynamic>{
        'businessId': 'x',
        'businessName': 'Abebe Barber',
        'earnedETB': 43.5,
        'paidOutETB': 0,
        'owedETB': 43.5,
        'onHoldETB': 10,
        'payoutAccount': <String, dynamic>{
          'bankName': 'telebirr',
          'accountName': 'Abel',
          'accountNumber': '251911000000',
        },
      });
      expect(b.hasAccount, isTrue);
      expect(b.owedETB, 43.5);
      final none = OwedBusiness.fromApi(<String, dynamic>{
        'businessId': 'y',
        'businessName': 'Selam',
        'earnedETB': 0,
        'paidOutETB': 0,
        'owedETB': 0,
        'onHoldETB': 5,
        'payoutAccount': null,
      });
      expect(none.hasAccount, isFalse);
    });

    test('payment breakdown says who holds the money', () {
      final p = AdminPayment.fromApi(<String, dynamic>{
        'id': 'p',
        'bookingId': 'b',
        'bookingReference': 'BE-1',
        'businessName': 'Abebe',
        'customerName': 'Sara',
        'gateway': 'CHAPA',
        'merchantReference': 'BOTA1',
        'status': 'SUCCEEDED',
        'amountETB': 50,
        'customerFeeETB': 1.25,
        'platformFeeETB': 5,
        'splitETB': 45,
        'paidAt': '2026-12-08T09:05:00.000Z',
        'createdAt': '2026-12-08T09:00:00.000Z',
        'refund': <String, dynamic>{
          'id': 'r',
          'amountETB': 51.25,
          'reason': 'BUSINESS_CANCELLED',
          'status': 'PENDING',
          'attempts': 0,
          'lastError': null,
          'resolvedNote': null,
          'createdAt': '2026-12-08T10:00:00.000Z',
        },
      });
      expect(
        paymentBreakdown(p),
        'BOTA ETB 5 · customer fee ETB 1.25 · sent to business ETB 45',
      );
      expect(p.refund?.amountETB, 51.25);
      expect(refundReasonLabel(p.refund!.reason), 'Business cancelled');
    });
  });

  group('admin payments screen', () {
    testWidgets('decides a dispute with a note', (tester) async {
      final src = _FakeSource()..disputes = [_dispute];
      await tester.pumpWidget(
        MaterialApp(home: AdminPaymentsScreen(source: src)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('I was there, it was closed'), findsOneWidget);

      await tester.tap(find.text('Refund customer'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Shop was closed');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Refund'));
      await tester.pumpAndSettle();
      expect(src.calls, ['decide d1 true Shop was closed']);
      expect(find.text('Nothing needs you right now.'), findsOneWidget);
    });

    testWidgets('records a payout for what is owed', (tester) async {
      final src = _FakeSource()
        ..owing = [
          const OwedBusiness(
            businessId: 'biz',
            businessName: 'Abebe Barber',
            earnedETB: 43.5,
            paidOutETB: 0,
            owedETB: 43.5,
            onHoldETB: 0,
          ),
        ];
      await tester.pumpWidget(
        MaterialApp(home: AdminPaymentsScreen(source: src)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Owed'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No payout account yet'), findsOneWidget);
      await tester.tap(find.text('Record payout'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'CBE-778');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Record ETB 43.50'));
      await tester.pumpAndSettle();
      expect(src.calls, ['payout biz 43.5 CBE-778']);
    });
  });
}
