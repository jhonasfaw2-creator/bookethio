import 'package:ethio_booking/models/provider_models.dart';
import 'package:ethio_booking/models/service_provider_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    "the owner's business carries its cover and gallery as full addresses",
    () {
      final b = ProviderBusinessModel.fromApi({
        'id': 'b1',
        'businessName': 'Abebe Barber',
        'categoryId': 'barber',
        'location': 'Bole',
        'status': 'PENDING',
        'ratingAvg': 0,
        'ratingCount': 0,
        'openTime': 8,
        'closeTime': 20,
        'coverUrl': '/uploads/c.webp',
        'gallery': ['/uploads/a.webp', '/uploads/b.webp'],
      });
      expect(b.coverImageUrl, endsWith('/uploads/c.webp'));
      expect(b.coverImageUrl, startsWith('http'));
      expect(b.gallery, hasLength(2));
      expect(b.gallery.first, endsWith('/uploads/a.webp'));
    },
  );

  test("the public business page carries the gallery", () {
    final p = ServiceProviderModel.fromDetailApi({
      'id': 'b1',
      'name': 'Abebe Barber',
      'location': 'Bole',
      'gallery': ['/uploads/a.webp'],
    });
    expect(p.gallery.single, endsWith('/uploads/a.webp'));
  });

  test('no gallery is an empty list', () {
    final p = ServiceProviderModel.fromDetailApi({
      'id': 'b1',
      'name': 'Abebe Barber',
      'location': 'Bole',
    });
    expect(p.gallery, isEmpty);
  });
}
