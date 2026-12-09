import 'package:flutter/foundation.dart';

// -----------------------------------------------------------------------------
// ENUMS
// -----------------------------------------------------------------------------
enum VerificationStatus { pending, approved, rejected, suspended }

extension VerificationStatusX on VerificationStatus {
  String get label {
    switch (this) {
      case VerificationStatus.pending:
        return 'Pending';
      case VerificationStatus.approved:
        return 'Approved';
      case VerificationStatus.rejected:
        return 'Rejected';
      case VerificationStatus.suspended:
        return 'Suspended';
    }
  }
}

enum AdminBookingStatus { pending, confirmed, completed, cancelled }

extension AdminBookingStatusX on AdminBookingStatus {
  String get label {
    switch (this) {
      case AdminBookingStatus.pending:
        return 'Pending';
      case AdminBookingStatus.confirmed:
        return 'Confirmed';
      case AdminBookingStatus.completed:
        return 'Completed';
      case AdminBookingStatus.cancelled:
        return 'Cancelled';
    }
  }
}

enum AdminUserRole { customer, provider, admin }

// -----------------------------------------------------------------------------
// USERS
// -----------------------------------------------------------------------------
@immutable
class AdminUser {
  final String id;
  final String name;
  final String phone;
  final String email;
  final AdminUserRole role;
  final DateTime joinedAt;
  final bool isActive;

  const AdminUser({
    required this.id,
    required this.name,
    required this.phone,
    required this.email,
    required this.role,
    required this.joinedAt,
    required this.isActive,
  });
}

// -----------------------------------------------------------------------------
// BUSINESSES
// -----------------------------------------------------------------------------
@immutable
class AdminBusiness {
  final String id;
  final String name;
  final String category;
  final String location;
  final String ownerName;
  final String phone;
  final double rating;
  final int bookingCount;
  final VerificationStatus status;
  final DateTime registeredAt;
  final String? description;
  final String? ownerEmail;
  final String? ownerPhone;
  final List<Map<String, dynamic>> services;
  final List<Map<String, dynamic>> workingHours;

  const AdminBusiness({
    required this.id,
    required this.name,
    required this.category,
    required this.location,
    required this.ownerName,
    required this.phone,
    required this.rating,
    required this.bookingCount,
    required this.status,
    required this.registeredAt,
    this.description,
    this.ownerEmail,
    this.ownerPhone,
    this.services = const [],
    this.workingHours = const [],
  });
}

// -----------------------------------------------------------------------------
// BOOKINGS
// -----------------------------------------------------------------------------
@immutable
class AdminBooking {
  final String id;
  final String customerName;
  final String businessName;
  final String serviceName;
  final double amountETB;
  final DateTime scheduledAt;
  final AdminBookingStatus status;
  final String? customerPhone;
  final String? providerPhone;
  final int? durationMinutes;
  final String? notes;

  const AdminBooking({
    required this.id,
    required this.customerName,
    required this.businessName,
    required this.serviceName,
    required this.amountETB,
    required this.scheduledAt,
    required this.status,
    this.customerPhone,
    this.providerPhone,
    this.durationMinutes,
    this.notes,
    this.reference,
  });

  /// The server's booking reference, e.g. "BE-7KQ2MX".
  final String? reference;
}

// -----------------------------------------------------------------------------
// CATEGORIES
// -----------------------------------------------------------------------------
@immutable
class AdminCategory {
  final String id;
  final String name;
  final String iconName; // emoji or icon name for display
  final int businessCount;
  final bool isActive;

  const AdminCategory({
    required this.id,
    required this.name,
    required this.iconName,
    required this.businessCount,
    required this.isActive,
  });
}

// -----------------------------------------------------------------------------
// OVERVIEW STATS
// -----------------------------------------------------------------------------
@immutable
class AdminStats {
  final int totalUsers;
  final int activeBusinesses;
  final int totalBookings;
  final int pendingVerifications;
  final double totalRevenueETB;
  final int newUsersThisWeek;
  final int newBusinessesThisWeek;

  const AdminStats({
    required this.totalUsers,
    required this.activeBusinesses,
    required this.totalBookings,
    required this.pendingVerifications,
    required this.totalRevenueETB,
    required this.newUsersThisWeek,
    required this.newBusinessesThisWeek,
  });
}
