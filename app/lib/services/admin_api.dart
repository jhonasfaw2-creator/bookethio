import 'package:flutter/foundation.dart';
import '../models/admin_models.dart';
import '../models/admin_payments.dart';
import 'api_client.dart';

class AdminOverviewData {
  const AdminOverviewData({
    required this.stats,
    required this.recentBookings,
    required this.pendingBusinesses,
    required this.recentActivity,
  });
  final AdminStats stats;
  final List<AdminBooking> recentBookings;
  final List<AdminBusiness> pendingBusinesses;
  final List<Map<String, dynamic>> recentActivity;
}

class AdminApi implements AdminPaymentsSource {
  AdminApi._();
  static final AdminApi instance = AdminApi._();
  final ApiClient _api = ApiClient();

  Future<AdminOverviewData> overview() async {
    final json = await _api.get('/admin/overview');
    return AdminOverviewData(
      stats: _stats(json['stats'] as Map<String, dynamic>),
      recentBookings: (json['recentBookings'] as List)
          .cast<Map<String, dynamic>>()
          .map(bookingFromJson)
          .toList(),
      pendingBusinesses: (json['pendingBusinesses'] as List)
          .cast<Map<String, dynamic>>()
          .map(_business)
          .toList(),
      recentActivity: (json['recentActivity'] as List)
          .cast<Map<String, dynamic>>(),
    );
  }

  Future<Map<String, dynamic>> reports() => _api.get('/admin/reports');

  /// Reviews people reported, most reported first, waiting for a decision.
  Future<List<Map<String, dynamic>>> reportedReviews() async {
    final json = await _api.get('/admin/reviews/reported');
    return (json['reviews'] as List).cast<Map<String, dynamic>>();
  }

  /// Hides a reported review, or keeps it; either way its reports are settled.
  Future<void> moderateReview(String id, {required bool hidden}) async {
    await _api.patch('/admin/reviews/$id', body: {'hidden': hidden});
  }

  Future<List<AdminUser>> users({String? query, AdminUserRole? role}) async {
    final json = await _api.get(
      _path('/admin/users', {
        'q': query,
        'role': switch (role) {
          AdminUserRole.customer => 'CUSTOMER',
          AdminUserRole.provider => 'PROVIDER',
          AdminUserRole.admin => 'ADMIN',
          null => null,
        },
      }),
    );
    return (json['users'] as List)
        .cast<Map<String, dynamic>>()
        .map(_user)
        .toList();
  }

  Future<List<AdminBusiness>> businesses({
    String? query,
    VerificationStatus? status,
  }) async {
    final json = await _api.get(
      _path('/admin/businesses', {
        'q': query,
        'status': switch (status) {
          VerificationStatus.pending => 'PENDING',
          VerificationStatus.approved => 'APPROVED',
          VerificationStatus.rejected => 'REJECTED',
          VerificationStatus.suspended => 'SUSPENDED',
          null => null,
        },
      }),
    );
    return (json['businesses'] as List)
        .cast<Map<String, dynamic>>()
        .map(_business)
        .toList();
  }

  Future<List<AdminBooking>> bookings({
    String? query,
    AdminBookingStatus? status,
  }) async {
    final json = await _api.get(
      _path('/admin/bookings', {
        'q': query,
        'status': switch (status) {
          AdminBookingStatus.pending => 'PENDING',
          AdminBookingStatus.confirmed => 'CONFIRMED',
          AdminBookingStatus.completed => 'COMPLETED',
          AdminBookingStatus.cancelled => 'CANCELLED',
          null => null,
        },
      }),
    );
    return (json['bookings'] as List)
        .cast<Map<String, dynamic>>()
        .map(bookingFromJson)
        .toList();
  }

  Future<List<AdminCategory>> categories() async {
    final json = await _api.get('/admin/categories');
    return (json['categories'] as List)
        .cast<Map<String, dynamic>>()
        .map(_category)
        .toList();
  }

  Future<void> setUserActive(String id, bool isActive) async {
    await _api.patch('/admin/users/$id/status', body: {'isActive': isActive});
  }

  Future<void> setBusinessStatus(String id, VerificationStatus status) async {
    await _api.patch(
      '/admin/businesses/$id/status',
      body: {
        'status': switch (status) {
          VerificationStatus.pending => 'PENDING',
          VerificationStatus.approved => 'APPROVED',
          VerificationStatus.rejected => 'REJECTED',
          VerificationStatus.suspended => 'SUSPENDED',
        },
      },
    );
  }

  Future<void> createCategory({
    required String name,
    required String iconName,
  }) async {
    await _api.post(
      '/admin/categories',
      body: {'name': name, 'iconName': iconName},
    );
  }

  Future<void> updateCategory(AdminCategory category) async {
    await _api.patch(
      '/admin/categories/${category.id}',
      body: {
        'name': category.name,
        'iconName': category.iconName,
        'isActive': category.isActive,
      },
    );
  }

  // ── Payments (decision 28) ──

  List<Map<String, dynamic>> _rows(Map<String, dynamic> json, String key) =>
      (json[key] as List).cast<Map<String, dynamic>>();

  @override
  Future<List<AdminRefund>> failedRefunds() async => _rows(
    await _api.get('/admin/refunds?status=FAILED'),
    'refunds',
  ).map(AdminRefund.fromApi).toList();

  @override
  Future<List<AdminDispute>> openDisputes() async => _rows(
    await _api.get('/admin/disputes?status=OPEN'),
    'disputes',
  ).map(AdminDispute.fromApi).toList();

  @override
  Future<List<OwedBusiness>> owed() async => _rows(
    await _api.get('/admin/payouts/owed'),
    'businesses',
  ).map(OwedBusiness.fromApi).toList();

  @override
  Future<List<AdminPayment>> payments({String? query}) async => _rows(
    await _api.get(_path('/admin/payments', {'q': query})),
    'payments',
  ).map(AdminPayment.fromApi).toList();

  @override
  Future<void> retryRefund(String id) async {
    await _api.post('/admin/refunds/$id/retry');
  }

  @override
  Future<void> resolveRefund(String id, String note) async {
    await _api.post('/admin/refunds/$id/resolve', body: {'note': note});
  }

  @override
  Future<void> decideDispute(
    String id, {
    required bool refund,
    required String note,
  }) async {
    await _api.post(
      '/admin/disputes/$id/decide',
      body: {'refund': refund, 'note': note},
    );
  }

  @override
  Future<void> recordPayout({
    required String businessId,
    required double amountETB,
    required String reference,
    String? note,
  }) async {
    await _api.post(
      '/admin/payouts',
      body: {
        'businessId': businessId,
        'amountETB': amountETB,
        'reference': reference,
        if (note != null && note.isNotEmpty) 'note': note,
      },
    );
  }

  static String _path(String path, Map<String, String?> values) {
    final query = values
      ..removeWhere((_, value) => value == null || value.isEmpty);
    return query.isEmpty ? path : '$path?${Uri(queryParameters: query).query}';
  }

  static int _int(dynamic value) => (value as num?)?.toInt() ?? 0;
  static double _double(dynamic value) => (value as num?)?.toDouble() ?? 0;

  static AdminStats _stats(Map<String, dynamic> json) => AdminStats(
    totalUsers: _int(json['totalUsers']),
    activeBusinesses: _int(json['activeBusinesses']),
    totalBookings: _int(json['totalBookings']),
    pendingVerifications: _int(json['pendingVerifications']),
    totalRevenueETB: _double(json['totalRevenueETB']),
    newUsersThisWeek: _int(json['newUsersThisWeek']),
    newBusinessesThisWeek: _int(json['newBusinessesThisWeek']),
  );

  static AdminUser _user(Map<String, dynamic> json) => AdminUser(
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    phone: (json['phone'] as String?) ?? '',
    email: (json['email'] as String?) ?? '',
    role: switch (json['role']) {
      'PROVIDER' => AdminUserRole.provider,
      'ADMIN' => AdminUserRole.admin,
      _ => AdminUserRole.customer,
    },
    joinedAt: DateTime.parse(json['createdAt'] as String).toLocal(),
    isActive: json['isActive'] as bool? ?? false,
  );

  static AdminBusiness _business(Map<String, dynamic> json) => AdminBusiness(
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    category: (json['category'] as String?) ?? '',
    location: (json['location'] as String?) ?? '',
    ownerName: (json['ownerName'] as String?) ?? '',
    phone: (json['phone'] as String?) ?? '',
    rating: _double(json['rating']),
    bookingCount: _int(json['bookingCount']),
    status: _verificationStatus(json['status'] as String?),
    registeredAt: DateTime.parse(json['registeredAt'] as String).toLocal(),
    description: json['description'] as String?,
    ownerEmail: json['ownerEmail'] as String?,
    ownerPhone: json['ownerPhone'] as String?,
    services: ((json['services'] as List?) ?? const [])
        .cast<Map<String, dynamic>>(),
    workingHours: ((json['workingHours'] as List?) ?? const [])
        .cast<Map<String, dynamic>>(),
  );

  @visibleForTesting
  static AdminBooking bookingFromJson(Map<String, dynamic> json) =>
      AdminBooking(
        id: json['id'] as String,
        reference: json['reference'] as String?,
        customerName: (json['customerName'] as String?) ?? '',
        businessName: (json['businessName'] as String?) ?? '',
        serviceName: (json['serviceName'] as String?) ?? '',
        amountETB: _double(json['amountETB']),
        scheduledAt: DateTime.parse(json['scheduledAt'] as String).toLocal(),
        status: _bookingStatus(json['status'] as String?),
        customerPhone: json['customerPhone'] as String?,
        providerPhone: json['providerPhone'] as String?,
        durationMinutes: _int(json['durationMinutes']),
        notes: json['notes'] as String?,
      );

  static AdminCategory _category(Map<String, dynamic> json) => AdminCategory(
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    iconName: (json['iconName'] as String?) ?? '🏷️',
    businessCount: _int(json['businessCount']),
    isActive: json['isActive'] as bool? ?? false,
  );

  static VerificationStatus _verificationStatus(String? status) =>
      switch (status) {
        'APPROVED' => VerificationStatus.approved,
        'REJECTED' => VerificationStatus.rejected,
        'SUSPENDED' => VerificationStatus.suspended,
        _ => VerificationStatus.pending,
      };

  static AdminBookingStatus _bookingStatus(String? status) => switch (status) {
    'CONFIRMED' => AdminBookingStatus.confirmed,
    'COMPLETED' => AdminBookingStatus.completed,
    'CANCELLED' => AdminBookingStatus.cancelled,
    _ => AdminBookingStatus.pending,
  };
}
