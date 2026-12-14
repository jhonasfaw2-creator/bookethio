import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:ethio_booking/screens/search_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const CategoryModel _barber = CategoryModel(
  id: 'barber',
  titleEn: 'Barber',
  titleAm: 'ፀጉር',
  icon: Icons.content_cut,
);
const CategoryModel _spa = CategoryModel(
  id: 'spa',
  titleEn: 'Spa',
  titleAm: 'ስፓ',
  icon: Icons.spa,
);

ServiceProviderModel _place(
  String id,
  String name,
  double price,
  CategoryModel c,
) => ServiceProviderModel(
  id: id,
  name: name,
  imageUrl: null,
  isVerified: false,
  rating: 4.8,
  reviewCount: 12,
  location: 'Bole',
  startingPriceETB: price,
  category: c,
);

class _FakeApi implements SearchApi {
  final List<ServiceProviderModel> all = <ServiceProviderModel>[
    _place('1', 'Abebe Barber', 200, _barber),
    _place('2', 'Lulit Spa', 900, _spa),
  ];
  String? lastCategory;

  @override
  Future<List<CategoryModel>> categories() async => <CategoryModel>[
    _barber,
    _spa,
  ];

  @override
  Future<List<ServiceProviderModel>> search({
    String? query,
    String? categoryId,
    required String sort,
    String? near,
    bool atHome = false,
  }) async {
    lastCategory = categoryId;
    return all
        .where(
          (p) =>
              (categoryId == null || p.category.id == categoryId) &&
              (query == null ||
                  p.name.toLowerCase().contains(query.toLowerCase())),
        )
        .toList();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<_FakeApi> open(
    WidgetTester tester, {
    ValueChanged<ServiceProviderModel>? onOpen,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final _FakeApi api = _FakeApi();
    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(api: api, onOpenProvider: onOpen, onClose: () {}),
      ),
    );
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('before typing it offers filters and the Browse grid', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Quick filters'), findsOneWidget);
    expect(find.text('Browse'), findsOneWidget);
    expect(find.text('Spa'), findsOneWidget);
  });

  testWidgets('typing shows the matching places', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'abebe');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('1 place'), findsOneWidget);
    expect(find.text('Abebe Barber'), findsOneWidget);
  });

  testWidgets('a Browse tile searches that kind and can be dropped', (
    tester,
  ) async {
    final _FakeApi api = await open(tester);
    await tester.tap(find.text('Spa'));
    await tester.pumpAndSettle();
    expect(api.lastCategory, 'spa');
    expect(find.text('Lulit Spa'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Remove Spa'));
    await tester.pumpAndSettle();
    expect(find.text('Browse'), findsOneWidget);
  });

  testWidgets('Under ETB 500 keeps only the cheaper places', (tester) async {
    await open(tester);
    await tester.tap(find.text('Under ETB 500'));
    await tester.pumpAndSettle();
    expect(find.text('Abebe Barber'), findsOneWidget);
    expect(find.text('Lulit Spa'), findsNothing);
  });

  testWidgets('opening a result remembers the search', (tester) async {
    ServiceProviderModel? opened;
    await open(tester, onOpen: (p) => opened = p);
    await tester.enterText(find.byType(TextField), 'lulit');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lulit Spa'));
    await tester.pumpAndSettle();
    expect(opened?.id, '2');
    expect(await RecentSearches.instance.load(), <String>['lulit']);
  });
}
