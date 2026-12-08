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
    );
  }

  ServiceModel copyWith({
    String? id,
    String? name,
    int? durationMinutes,
    double? priceETB,
    String? description,
  }) {
    return ServiceModel(
      id: id ?? this.id,
      name: name ?? this.name,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      priceETB: priceETB ?? this.priceETB,
      description: description ?? this.description,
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
          other.description == description;

  @override
  int get hashCode =>
      Object.hash(id, name, durationMinutes, priceETB, description);

  @override
  String toString() => 'ServiceModel($id, $name)';
}
