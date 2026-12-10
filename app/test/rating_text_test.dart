import 'package:ethio_booking/models/category_model.dart';
import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ServiceProviderModel provider({required double rating, required int count}) =>
    ServiceProviderModel(
      id: 'p',
      name: 'Test',
      imageUrl: '',
      isVerified: false,
      rating: rating,
      reviewCount: count,
      location: 'Bole',
      startingPriceETB: 300,
      category: const CategoryModel(
        id: 'barber',
        titleEn: 'Barber',
        titleAm: 'ፀጉር',
        icon: Icons.content_cut,
      ),
    );

void main() {
  test('no reviews reads as New, not 0.0', () {
    final p = provider(rating: 0, count: 0);
    expect(p.ratingText, 'New');
    expect(p.reviewCountText, '');
    expect(p.ratingSemantics, 'New, no reviews yet');
  });

  test('reviewed businesses show the score and count', () {
    final p = provider(rating: 4.75, count: 12);
    expect(p.ratingText, '4.8');
    expect(p.reviewCountText, '(12)');
    expect(p.ratingSemantics, 'Rated 4.8 out of 5 from 12 reviews');
  });
}
