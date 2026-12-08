import 'package:flutter/material.dart';

/// A verified-customer review shown in the profile screen's Reviews
/// section (§19.3.6): author, star rating, relative date, and comment.
@immutable
final class ReviewModel {
  const ReviewModel({
    required this.id,
    required this.authorName,
    required this.rating,
    required this.comment,
    required this.createdAt,
    this.isVerifiedCustomer = false,
  }) : assert(rating >= 1 && rating <= 5, 'rating is a 1–5 star value');

  final String id;

  /// Display name, e.g. "Selam T." — may be Amharic; rendered via fallback.
  final String authorName;

  /// Individual star rating, 1–5.
  final double rating;

  /// The review body.
  final String comment;

  /// When the review was posted; rendered as relative copy.
  final DateTime createdAt;

  /// Whether the platform confirmed this customer completed a booking —
  /// drives the "Verified customer" badge (§10.1).
  final bool isVerifiedCustomer;

  /// Initials for the author avatar chip ("Selam T." → "ST").
  String get initials {
    final List<String> parts =
        authorName.trim().split(RegExp(r'\s+'))..removeWhere((String p) => p.isEmpty);
    if (parts.isEmpty) return '?';
    final String first = parts.first[0];
    final String last = parts.length > 1 ? parts.last[0] : '';
    return ('$first$last').toUpperCase();
  }

  /// Relative date copy ("Today", "2 weeks ago") for the review header.
  String get formattedDate {
    final Duration delta = DateTime.now().difference(createdAt);
    final int days = delta.inDays;

    if (days <= 0) return 'Today';
    if (days == 1) return 'Yesterday';
    if (days < 7) return '$days days ago';
    final int weeks = days ~/ 7;
    if (weeks < 5) return weeks == 1 ? '1 week ago' : '$weeks weeks ago';
    final int months = days ~/ 30;
    if (months < 12) return months == 1 ? '1 month ago' : '$months months ago';
    final int years = days ~/ 365;
    return years == 1 ? '1 year ago' : '$years years ago';
  }

  ReviewModel copyWith({
    String? id,
    String? authorName,
    double? rating,
    String? comment,
    DateTime? createdAt,
    bool? isVerifiedCustomer,
  }) {
    return ReviewModel(
      id: id ?? this.id,
      authorName: authorName ?? this.authorName,
      rating: rating ?? this.rating,
      comment: comment ?? this.comment,
      createdAt: createdAt ?? this.createdAt,
      isVerifiedCustomer: isVerifiedCustomer ?? this.isVerifiedCustomer,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReviewModel &&
          other.id == id &&
          other.authorName == authorName &&
          other.rating == rating &&
          other.comment == comment &&
          other.createdAt == createdAt &&
          other.isVerifiedCustomer == isVerifiedCustomer;

  @override
  int get hashCode => Object.hash(
      id, authorName, rating, comment, createdAt, isVerifiedCustomer);

  @override
  String toString() => 'ReviewModel($id, $authorName, $rating★)';
}
