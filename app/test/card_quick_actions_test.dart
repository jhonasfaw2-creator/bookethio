import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:ethio_booking/widgets/business_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const ServiceProviderModel _place = ServiceProviderModel(
  id: 'p1',
  name: 'Abebe Barber',
  imageUrl: null,
  isVerified: false,
  rating: 4.8,
  reviewCount: 3,
  location: 'Bole',
  startingPriceETB: 200,
  category: CategoryModel(
    id: 'barber',
    titleEn: 'Barber',
    titleAm: '',
    icon: Icons.cut,
  ),
);

void main() {
  testWidgets('holding a card offers Book, Save, Share and Directions', (
    tester,
  ) async {
    int opened = 0;
    int saved = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: BusinessCard(
              provider: _place,
              saved: false,
              onTap: () => opened++,
              onToggleSave: () => saved++,
            ),
          ),
        ),
      ),
    );
    await tester.longPress(find.text('Abebe Barber'));
    await tester.pumpAndSettle();
    expect(find.text('Book'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Directions'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, 1);

    await tester.longPress(find.text('Abebe Barber'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Book'));
    await tester.pumpAndSettle();
    expect(opened, 1);
  });
}
