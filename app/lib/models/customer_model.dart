import 'package:flutter/material.dart';

import 'auth_models.dart';

/// The signed-in customer's demo identity, shown on the You / profile tab
/// (§19.5). Placeholder values until the account feature lands (Prompt 9) —
/// every field is overridable so a repository or auth provider can supply
/// the real user without touching the screen.
@immutable
final class CustomerModel {
  const CustomerModel({
    this.name = 'Hanna',
    this.phone = '+251 9•• ••• ••',
    this.photoUrl,
    this.city = 'Addis Ababa',
    this.area = 'Bole',
  });

  /// The signed-in person. Falls back to the phone number until they've
  /// given a name.
  factory CustomerModel.fromSession(AuthSession session) => CustomerModel(
    name: (session.displayName?.trim().isNotEmpty ?? false)
        ? session.displayName!.trim()
        : session.phoneNumber,
    phone: session.phoneNumber,
    photoUrl: session.photoPath,
  );

  /// Display name, Amharic or Latin; rendered via font fallback.
  final String name;

  /// Phone in display form, e.g. "+251 911 234 567".
  final String phone;

  /// Profile photo URL; null renders the initial-based avatar (§10.1).
  final String? photoUrl;

  /// Home city for the location-preferences row.
  final String city;

  /// Home area / neighborhood, e.g. "Bole".
  final String area;

  /// First grapheme of the display name for the initial-based avatar.
  /// Amharic syllables are single graphemes, so `characters` is the safe
  /// splitter — `name[0]` would still work for UTF-16 units but mangles
  /// combined sequences.
  String get initial => name.characters.first.toUpperCase();

  CustomerModel copyWith({
    String? name,
    String? phone,
    String? photoUrl,
    String? city,
    String? area,
  }) {
    return CustomerModel(
      name: name ?? this.name,
      phone: phone ?? this.phone,
      photoUrl: photoUrl ?? this.photoUrl,
      city: city ?? this.city,
      area: area ?? this.area,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomerModel &&
          other.name == name &&
          other.phone == phone &&
          other.photoUrl == photoUrl &&
          other.city == city &&
          other.area == area;

  @override
  int get hashCode => Object.hash(name, phone, photoUrl, city, area);

  @override
  String toString() => 'CustomerModel($name, $phone)';
}
