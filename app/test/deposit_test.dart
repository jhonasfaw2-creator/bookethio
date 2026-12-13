import 'package:ethio_booking/models/booking_models.dart';
import 'package:ethio_booking/models/service_model.dart';
import 'package:ethio_booking/models/availability_models.dart';
import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:ethio_booking/screens/booking_confirmation_screen.dart';
import 'package:ethio_booking/screens/pay_deposit_screen.dart';
import 'package:ethio_booking/screens/tab_screens.dart';
import 'package:ethio_booking/services/api_client.dart';
import 'package:ethio_booking/services/customer_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _now = DateTime.utc(2026, 12, 8, 9);

Map<String, dynamic> _deposit({
  bool paid = false,
  String? payBy = '2026-12-08T09:15:00.000Z',
  String freeCancelUntil = '2026-12-09T07:30:00.000Z',
  bool canMove = false,
  Map<String, dynamic>? refund,
}) => <String, dynamic>{
  'amountETB': 50,
  'payAtBusinessETB': 200,
  'payBy': payBy,
  'paid': paid,
  'freeCancelUntil': freeCancelUntil,
  'canMove': canMove,
  'refund': refund,
};

CustomerBookingModel _booking(String status, {Map<String, dynamic>? deposit}) =>
    CustomerBookingModel.fromApi(<String, dynamic>{
      'id': 'b1',
      'reference': 'BE-7KQ2MX',
      'status': status,
      'scheduledAt': '2026-12-10T07:30:00.000Z',
      'priceETB': 250,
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
      'deposit': deposit,
    });

void main() {
  group('booking model', () {
    test(
      'a held booking waits for payment and can be cancelled, not moved',
      () {
        final b = _booking('awaiting_payment', deposit: _deposit());
        expect(b.status, BookingStatus.awaitingPayment);
        expect(b.needsPayment, isTrue);
        expect(b.canCancel, isTrue);
        expect(b.canReschedule, isFalse);
        expect(upcomingCount(<CustomerBookingModel>[b]), 1);
        expect(b.deposit!.amountETB, 50);
        expect(b.deposit!.payBy, DateTime.utc(2026, 12, 8, 9, 15).toLocal());
      },
    );

    test('a paid booking moves only while the server allows it', () {
      final early = _booking(
        'confirmed',
        deposit: _deposit(paid: true, payBy: null, canMove: true),
      );
      final late = _booking(
        'confirmed',
        deposit: _deposit(paid: true, payBy: null),
      );
      expect(early.canReschedule, isTrue);
      expect(late.canReschedule, isFalse);
    });

    test('a booking without a deposit is unchanged', () {
      final b = _booking('confirmed');
      expect(b.deposit, isNull);
      expect(b.canReschedule, isTrue);
      expect(depositSummary(b, _now), isNull);
    });

    test('the service carries its deposit', () {
      final s = ServiceModel.fromApi(<String, dynamic>{
        'id': 's1',
        'name': 'Haircut',
        'durationMinutes': 30,
        'priceETB': 250,
        'depositETB': 50,
      });
      expect(s.formattedDeposit, 'ETB 50');
      final free = ServiceModel.fromApi(<String, dynamic>{
        'id': 's2',
        'name': 'Trim',
        'durationMinutes': 15,
        'priceETB': 100,
        'depositETB': null,
      });
      expect(free.formattedDeposit, isNull);
    });

    test('birr amounts read naturally', () {
      expect(formatEtb(50), 'ETB 50');
      expect(formatEtb(51.25), 'ETB 51.25');
      expect(formatEtb(1250), 'ETB 1,250');
    });
  });

  group('what the card and the cancel dialog say', () {
    test('paid, unpaid and refunded deposits', () {
      expect(
        depositSummary(
          _booking('confirmed', deposit: _deposit(paid: true, payBy: null)),
          _now,
        ),
        'Deposit ETB 50 paid · ETB 200 at the business',
      );
      expect(
        depositSummary(_booking('awaiting_payment', deposit: _deposit()), _now),
        startsWith('Held until'),
      );
      expect(
        depositSummary(
          _booking(
            'cancelled',
            deposit: _deposit(
              paid: true,
              refund: <String, dynamic>{'amountETB': 51.25, 'status': 'done'},
            ),
          ),
          _now,
        ),
        'ETB 51.25 refunded',
      );
      expect(
        depositSummary(
          _booking(
            'cancelled',
            deposit: _deposit(
              paid: true,
              refund: <String, dynamic>{'amountETB': 50, 'status': 'pending'},
            ),
          ),
          _now,
        ),
        'ETB 50 refund on its way',
      );
    });

    test('cancelling early gives the deposit back; late keeps it', () {
      final paid = _booking(
        'confirmed',
        deposit: _deposit(paid: true, payBy: null),
      );
      expect(
        cancelConsequence(paid, _now),
        contains('comes back through Chapa'),
      );
      expect(
        cancelConsequence(paid, DateTime.utc(2026, 12, 9, 8)),
        contains('the ETB 50 deposit goes to Abebe Barber'),
      );
      expect(
        cancelConsequence(
          _booking('awaiting_payment', deposit: _deposit()),
          _now,
        ),
        'Cancel your appointment at Abebe Barber?',
      );
    });
  });

  group('booking with a deposit', () {
    BookingDraftModel draft() => BookingDraftModel(
      service: const ServiceModel(
        id: 's1',
        name: 'Haircut',
        durationMinutes: 30,
        priceETB: 250,
        depositETB: 50,
      ),
      provider: const ServiceProviderModel(
        id: 'p1',
        name: 'Abebe Barber',
        imageUrl: null,
        isVerified: true,
        rating: 0,
        reviewCount: 0,
        location: 'Bole',
        startingPriceETB: 250,
        category: CategoryModel(
          id: 'hair',
          titleEn: 'Hair',
          titleAm: '',
          icon: Icons.content_cut,
        ),
      ),
      date: DateTime(2026, 12, 10),
      slot: const TimeSlotModel(
        id: '2026-12-10T07:30:00.000Z',
        hour: 10,
        minute: 30,
      ),
    );

    testWidgets(
      'shows the split, then the pay step; leaving it keeps the hold',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        var payOpened = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: BookingConfirmationScreen(
              draft: draft(),
              onConfirm: (_) async =>
                  _booking('awaiting_payment', deposit: _deposit()),
              payDeposit: (_, _) async {
                payOpened++;
                return null;
              },
            ),
          ),
        );
        expect(find.text('Deposit, pay now'), findsOneWidget);
        expect(find.text('ETB 50'), findsOneWidget);
        expect(find.text('ETB 200'), findsOneWidget);
        await tester.tap(find.text('Pay ETB 50'));
        await tester.pumpAndSettle();
        expect(payOpened, 1);
        expect(find.text('Pay to confirm'), findsOneWidget);
        expect(find.textContaining('We hold this time until'), findsOneWidget);
      },
    );

    testWidgets('paying confirms the booking', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: BookingConfirmationScreen(
            draft: draft(),
            onConfirm: (_) async =>
                _booking('awaiting_payment', deposit: _deposit()),
            payDeposit: (_, _) async => _booking(
              'confirmed',
              deposit: _deposit(paid: true, payBy: null),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Pay ETB 50'));
      await tester.pumpAndSettle();
      expect(find.text("You're booked"), findsOneWidget);
    });
  });

  group('pay screen', () {
    testWidgets('pays, then confirms on its own once the server says so', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final fake = _FakePayments();
      final opened = <Uri>[];
      CustomerBookingModel? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<CustomerBookingModel>(
                  MaterialPageRoute<CustomerBookingModel>(
                    builder: (_) => PayDepositScreen(
                      booking: _booking(
                        'awaiting_payment',
                        deposit: _deposit(),
                      ),
                      payments: fake,
                      openCheckout: (Uri u) async {
                        opened.add(u);
                        return true;
                      },
                      pollEvery: const Duration(seconds: 5),
                      now: () => _now,
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('We hold this time for you for 15:00'),
        findsOneWidget,
      );
      expect(find.text('Chapa'), findsOneWidget);
      expect(find.text('Test payment'), findsOneWidget);
      expect(find.textContaining('Free cancellation until'), findsOneWidget);

      await tester.tap(find.text('Pay ETB 50'));
      await tester.pump();
      expect(fake.started, <String>['chapa']);
      expect(opened.single.toString(), 'https://checkout.example/CH1');

      // Not paid yet: a manual check says so and stays.
      await tester.tap(find.text("I've paid, check now"));
      await tester.pump();
      expect(
        find.textContaining("haven't received the payment"),
        findsOneWidget,
      );

      // Paid on the payment page: the next automatic check pops with it.
      fake.paid = true;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(result?.status, BookingStatus.confirmed);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('after the hold ends, there is nothing to pay', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PayDepositScreen(
            booking: _booking('awaiting_payment', deposit: _deposit()),
            payments: _FakePayments(),
            now: () => DateTime.utc(2026, 12, 8, 9, 16),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('The time to pay is over'), findsOneWidget);
      expect(find.textContaining('Pay ETB'), findsNothing);
    });

    testWidgets('says so when paying in the app is off', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PayDepositScreen(
            booking: _booking('awaiting_payment', deposit: _deposit()),
            payments: _FakePayments(methods: const <String>[]),
            now: () => _now,
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining("isn't available right now"), findsOneWidget);
    });

    testWidgets('a refused start shows the reason', (
      WidgetTester tester,
    ) async {
      final fake = _FakePayments()..refuse = true;
      await tester.pumpWidget(
        MaterialApp(
          home: PayDepositScreen(
            booking: _booking('awaiting_payment', deposit: _deposit()),
            payments: fake,
            openCheckout: (_) async => true,
            now: () => _now,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Pay ETB 50'));
      await tester.pump();
      expect(
        find.text('The time to pay for this booking is over.'),
        findsOneWidget,
      );
    });
  });
}

class _FakePayments implements DepositPayments {
  _FakePayments({this.methods = const <String>['chapa', 'mock']});

  final List<String> methods;
  final List<String> started = <String>[];
  bool paid = false;
  bool refuse = false;

  @override
  Future<List<String>> listPaymentMethods() async => methods;

  @override
  Future<PaymentCheckout> startPayment(String bookingId, String method) async {
    if (refuse) {
      throw ApiException(
        statusCode: 409,
        code: 'PAYMENT_TIME_OVER',
        message: 'The time to pay for this booking is over.',
      );
    }
    started.add(method);
    return PaymentCheckout(
      checkoutUrl: 'https://checkout.example/CH1',
      amountETB: 50,
      payBy: DateTime.utc(2026, 12, 8, 9, 15),
    );
  }

  @override
  Future<CustomerBookingModel> checkPayment(String bookingId) async => paid
      ? _booking('confirmed', deposit: _deposit(paid: true, payBy: null))
      : _booking('awaiting_payment', deposit: _deposit());
}
