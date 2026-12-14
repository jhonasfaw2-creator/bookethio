import 'json_utils.dart';
import 'package:flutter/material.dart';

/// A single bookable service offered by a provider, shown on the provider
/// profile screen (name, duration, ETB price, short description).
@immutable
final class ServiceModel {
  const ServiceModel({
    required this.id,
    required this.name,
    required this.durationMinutes,
    required this.priceETB,
    this.description,
    this.depositETB,
    this.isPremium = false,
    this.atHome = false,
    this.included = const <String>[],
  });

  final String id;

  /// Display name, e.g. "Kadameesa (Braid Style)".
  final String name;

  /// Appointment length in whole minutes.
  final int durationMinutes;

  /// Price in Ethiopian Birr. Rendered with the "ETB" prefix per §10.2 —
  /// never "Birr" in UI strings.
  final double priceETB;

  /// One-line description shown under the service name.
  final String? description;

  /// What the customer pays upfront to book; null when booking is free.
  final double? depositETB;

  /// A premium service: its own dark card on the business page.
  final bool isPremium;

  /// Also done at the customer's place (a home visit).
  final bool atHome;

  /// What a premium service includes ("Hot towel").
  final List<String> included;

  /// "ETB 50" for the deposit, or null when there is none.
  String? get formattedDeposit =>
      depositETB == null ? null : formatEtb(depositETB!);

  /// "45 min" / "2 hr 15 min" copy for the duration chip.
  String get formattedDuration {
    final int hours = durationMinutes ~/ 60;
    final int minutes = durationMinutes % 60;
    if (hours == 0) return '$minutes min';
    if (minutes == 0) return '$hours hr';
    return '$hours hr $minutes min';
  }

  /// "ETB 350" with thousands grouping (no "From" prefix on detail rows).
  String get formattedPrice {
    final int whole = priceETB.round();
    final String digits = whole.abs().toString();
    final StringBuffer grouped = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      grouped.write(digits[i]);
      final int remaining = digits.length - i - 1;
      if (remaining > 0 && remaining % 3 == 0) grouped.write(',');
    }
    return whole < 0 ? '-ETB $grouped' : 'ETB $grouped';
  }

  /// Builds from the API response.
  factory ServiceModel.fromApi(Map<String, dynamic> json) {
    return ServiceModel(
      id: json['id'] as String,
      name: json['name'] as String,
      durationMinutes: parseInt(json['durationMinutes']),
      description: json['description'] as String?,
      priceETB: (parseDouble(json['priceETB'])),
      depositETB: json['depositETB'] == null
          ? null
          : parseDouble(json['depositETB']),
      isPremium: (json['isPremium'] as bool?) ?? false,
      atHome: json['atHome'] == true,
      included: (json['included'] as List?)?.cast<String>() ?? const <String>[],
    );
  }

  ServiceModel copyWith({
    String? id,
    String? name,
    int? durationMinutes,
    double? priceETB,
    String? description,
    double? depositETB,
  }) {
    return ServiceModel(
      id: id ?? this.id,
      name: name ?? this.name,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      priceETB: priceETB ?? this.priceETB,
      description: description ?? this.description,
      depositETB: depositETB ?? this.depositETB,
      isPremium: isPremium,
      atHome: atHome,
      included: included,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ServiceModel &&
          other.id == id &&
          other.name == name &&
          other.durationMinutes == durationMinutes &&
          other.priceETB == priceETB &&
          other.description == description &&
          other.depositETB == depositETB;

  @override
  int get hashCode =>
      Object.hash(id, name, durationMinutes, priceETB, description, depositETB);

  @override
  String toString() => 'ServiceModel($id, $name)';
}

/// "ETB 1,250" or "ETB 51.25": whole birr without decimals, santim when there are any.
String formatEtb(double amount) {
  final bool whole = (amount * 100).round() % 100 == 0;
  final String number = whole
      ? amount.round().abs().toString()
      : amount.abs().toStringAsFixed(2);
  final List<String> parts = number.split('.');
  final String digits = parts[0];
  final StringBuffer grouped = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    grouped.write(digits[i]);
    final int remaining = digits.length - i - 1;
    if (remaining > 0 && remaining % 3 == 0) grouped.write(',');
  }
  final String text = parts.length > 1 ? '$grouped.${parts[1]}' : '$grouped';
  return amount < 0 ? '-ETB $text' : 'ETB $text';
}
