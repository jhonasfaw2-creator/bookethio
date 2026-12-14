import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:ethio_booking/screens/provider_growth_screens.dart';
import 'package:ethio_booking/widgets/growth_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Offers implements OffersApi {
  List<BusinessOffer> offers = <BusinessOffer>[];
  @override
  Future<List<BusinessOffer>> list() async => offers;
  @override
  Future<List<BusinessOffer>> add(
    String title,
    String? details,
    int days,
  ) async => offers = <BusinessOffer>[
    ...offers,
    BusinessOffer(
      id: 'o${offers.length}',
      title: title,
      details: details,
      endsAt: DateTime(2026, 12, 21),
    ),
  ];
  @override
  Future<List<BusinessOffer>> remove(String id) async =>
      offers = offers.where((o) => o.id != id).toList();
}

ServiceProviderModel _place({
  int? every,
  List<ProviderOffer> offers = const [],
}) => ServiceProviderModel(
  id: 'p1',
  name: 'Abebe Barber',
  imageUrl: null,
  isVerified: false,
  rating: 4.8,
  reviewCount: 3,
  location: 'Bole',
  startingPriceETB: 200,
  category: const CategoryModel(
    id: 'barber',
    titleEn: 'Barber',
    titleAm: '',
    icon: Icons.cut,
  ),
  loyaltyEvery: every,
  loyaltyReward: every == null ? null : 'a free haircut',
  offers: offers,
);

void main() {
  test('settings read in plain words', () {
    expect(loyaltyLine(5, 'a free haircut'), 'Every 5 visits: a free haircut');
    expect(loyaltyLine(null, null), 'Off');
    expect(comeBackLine(4), 'After 4 weeks without a visit');
    expect(untilLabel(DateTime(2026, 12, 21)), 'Until 21 Dec');
  });

  testWidgets('a loyalty card is set with how many visits and the reward', (
    tester,
  ) async {
    LoyaltyDraft? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async => got = await showLoyaltySheet(c),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8 visits'));
    await tester.enterText(find.byType(TextField), 'a free beard trim');
    await tester.pump();
    await tester.tap(find.text('Save loyalty card'));
    await tester.pumpAndSettle();
    expect(got?.every, 8);
    expect(got?.reward, 'a free beard trim');
  });

  testWidgets('offers are added and removed', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final _Offers api = _Offers();
    await tester.pumpWidget(MaterialApp(home: ProviderOffersScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add an offer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '20% off fades');
    await tester.pump();
    await tester.tap(find.text('Post offer'));
    await tester.pumpAndSettle();
    expect(find.text('20% off fades'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove 20% off fades'));
    await tester.pumpAndSettle();
    expect(find.text('20% off fades'), findsNothing);
  });

  testWidgets('a business page shows its offer and my loyalty progress', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GrowthStrip(
            provider: _place(
              every: 5,
              offers: <ProviderOffer>[
                ProviderOffer(
                  id: 'o1',
                  title: 'Student price',
                  endsAt: DateTime(2026, 12, 21),
                ),
              ],
            ),
            signedIn: true,
            loadProgress: (_) async => 3,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Student price'), findsOneWidget);
    expect(find.text('3 of 5 visits'), findsOneWidget);
  });

  testWidgets('nothing shows without offers or a card', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: GrowthStrip(provider: _place())),
      ),
    );
    expect(find.text('Loyalty card'), findsNothing);
  });
}
