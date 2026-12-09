import 'package:flutter/material.dart';

/// A bookable service category shown on Home and used to filter Search.
@immutable
final class CategoryModel {
  const CategoryModel({
    required this.id,
    required this.titleEn,
    required this.titleAm,
    required this.icon,
  });

  /// Stable identifier — never translated, safe for analytics & deep links.
  final String id;

  /// English display title, e.g. "Salon".
  final String titleEn;

  /// Amharic display title, e.g. "የፀጉር ቤት".
  final String titleAm;

  /// Material icon representing the category.
  final IconData icon;

  /// Resolves the display title for [locale]. Falls back to English when no
  /// Amharic title is provided.
  String titleFor(Locale? locale) =>
      (locale?.languageCode.toLowerCase() == 'am' && titleAm.isNotEmpty)
      ? titleAm
      : titleEn;

  /// Builds from the API response. `iconName` is an emoji from the server;
  /// for now we map known names to Material icons so home tiles keep working.
  factory CategoryModel.fromApi(Map<String, dynamic> json) {
    final String name = (json['name'] as String).toLowerCase();
    final String iconName = (json['iconName'] as String? ?? name).toLowerCase();
    return CategoryModel(
      id: json['id'] as String,
      titleEn: json['name'] as String,
      titleAm: json['name'] as String, // Amharic copy lands with l10n
      icon: iconFor(iconName),
    );
  }

  /// The icon keys the app knows. Admins pick from these so every category
  /// shows a real icon to customers.
  static const List<String> iconKeys = <String>[
    'barber',
    'beauty',
    'fitness',
    'medical',
    'auto',
    'photography',
    'cleaning',
    'moving',
    'other',
  ];

  /// The icon for a key from [iconKeys]; anything else is a storefront.
  static IconData iconFor(String name) {
    switch (name.toLowerCase()) {
      case 'beauty':
        return Icons.face_retouching_natural;
      case 'barber':
        return Icons.content_cut;
      case 'fitness':
        return Icons.fitness_center;
      case 'medical':
        return Icons.medical_services_outlined;
      case 'auto':
        return Icons.directions_car_outlined;
      case 'photography':
        return Icons.camera_alt_outlined;
      case 'cleaning':
        return Icons.cleaning_services;
      case 'moving':
        return Icons.local_shipping_outlined;
      default:
        return Icons.storefront_outlined;
    }
  }

  CategoryModel copyWith({
    String? id,
    String? titleEn,
    String? titleAm,
    IconData? icon,
  }) {
    return CategoryModel(
      id: id ?? this.id,
      titleEn: titleEn ?? this.titleEn,
      titleAm: titleAm ?? this.titleAm,
      icon: icon ?? this.icon,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategoryModel &&
          other.id == id &&
          other.titleEn == titleEn &&
          other.titleAm == titleAm &&
          other.icon == icon;

  @override
  int get hashCode => Object.hash(id, titleEn, titleAm, icon);

  @override
  String toString() => 'CategoryModel($id, $titleEn)';
}
