import 'package:flutter/foundation.dart';

import 'json_utils.dart';

/// Admin view of money (BOTA decision 28): payments, refunds that need a
/// person, no-show disputes and what BOTA owes businesses.

DateTime? _date(dynamic v) => v is String ? DateTime.parse(v).toLocal() : null;

/// Plain words for a refund's reason.
String refundReasonLabel(String reason) => switch (reason) {
  'BUSINESS_CANCELLED' => 'Business cancelled',
  'CUSTOMER_CANCELLED_EARLY' => 'Customer cancelled in time',
  'LATE_PAYMENT' => 'Paid after the hold ended',
  'DUPLICATE' => 'Paid twice',
  'NO_SHOW_DISPUTE' => 'No-show dispute upheld',
  _ => reason,
};

@immutable
class AdminRefund {
  const AdminRefund({
    required this.id,
    required this.amountETB,
    required this.reason,
    required this.status,
    required this.attempts,
    required this.createdAt,
    this.lastError,
    this.resolvedNote,
    this.bookingReference,
    this.businessName,
    this.customerName,
    this.customerPhone,
    this.gateway,
  });

  final String id;
  final double amountETB;
  final String reason;

  /// PENDING, SUCCEEDED or FAILED.
  final String status;
  final int attempts;
  final DateTime createdAt;
  final String? lastError;
  final String? resolvedNote;
  final String? bookingReference;
  final String? businessName;
  final String? customerName;
  final String? customerPhone;
  final String? gateway;

  factory AdminRefund.fromApi(Map<String, dynamic> json) => AdminRefund(
    id: json['id'] as String,
    amountETB: parseDouble(json['amountETB']),
    reason: json['reason'] as String,
    status: json['status'] as String,
    attempts: (json['attempts'] as num?)?.toInt() ?? 0,
    createdAt: _date(json['createdAt']) ?? DateTime.now(),
    lastError: json['lastError'] as String?,
    resolvedNote: json['resolvedNote'] as String?,
    bookingReference: json['bookingReference'] as String?,
    businessName: json['businessName'] as String?,
    customerName: json['customerName'] as String?,
    customerPhone: json['customerPhone'] as String?,
    gateway: json['gateway'] as String?,
  );
}

@immutable
class AdminPayment {
  const AdminPayment({
    required this.id,
    required this.bookingReference,
    required this.businessName,
    required this.customerName,
    required this.gateway,
    required this.status,
    required this.amountETB,
    required this.customerFeeETB,
    required this.platformFeeETB,
    required this.splitETB,
    required this.createdAt,
    this.paidAt,
    this.refund,
  });

  final String id;
  final String bookingReference;
  final String businessName;
  final String customerName;
  final String gateway;
  final String status;
  final double amountETB;
  final double customerFeeETB;
  final double platformFeeETB;

  /// Sent straight to the business by Chapa; the rest BOTA holds.
  final double splitETB;
  final DateTime createdAt;
  final DateTime? paidAt;
  final AdminRefund? refund;

  factory AdminPayment.fromApi(Map<String, dynamic> json) => AdminPayment(
    id: json['id'] as String,
    bookingReference: json['bookingReference'] as String,
    businessName: json['businessName'] as String,
    customerName: json['customerName'] as String,
    gateway: json['gateway'] as String,
    status: json['status'] as String,
    amountETB: parseDouble(json['amountETB']),
    customerFeeETB: parseDouble(json['customerFeeETB']),
    platformFeeETB: parseDouble(json['platformFeeETB']),
    splitETB: parseDouble(json['splitETB']),
    createdAt: _date(json['createdAt']) ?? DateTime.now(),
    paidAt: _date(json['paidAt']),
    refund: json['refund'] is Map<String, dynamic>
        ? AdminRefund.fromApi(json['refund'] as Map<String, dynamic>)
        : null,
  );
}

@immutable
class AdminDispute {
  const AdminDispute({
    required this.id,
    required this.bookingReference,
    required this.businessName,
    required this.businessPhone,
    required this.customerName,
    required this.customerPhone,
    required this.serviceName,
    required this.scheduledAt,
    required this.depositETB,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.noShowAt,
    this.decisionNote,
  });

  final String id;
  final String bookingReference;
  final String businessName;
  final String businessPhone;
  final String customerName;
  final String customerPhone;
  final String serviceName;
  final DateTime scheduledAt;
  final DateTime? noShowAt;
  final double depositETB;

  /// The customer's own words.
  final String reason;

  /// OPEN, REFUNDED or REJECTED.
  final String status;
  final String? decisionNote;
  final DateTime createdAt;

  factory AdminDispute.fromApi(Map<String, dynamic> json) => AdminDispute(
    id: json['id'] as String,
    bookingReference: json['bookingReference'] as String,
    businessName: json['businessName'] as String,
    businessPhone: json['businessPhone'] as String,
    customerName: json['customerName'] as String,
    customerPhone: json['customerPhone'] as String,
    serviceName: json['serviceName'] as String,
    scheduledAt: _date(json['scheduledAt']) ?? DateTime.now(),
    noShowAt: _date(json['noShowAt']),
    depositETB: parseDouble(json['depositETB']),
    reason: json['reason'] as String,
    status: json['status'] as String,
    decisionNote: json['decisionNote'] as String?,
    createdAt: _date(json['createdAt']) ?? DateTime.now(),
  );
}

/// Deposits BOTA holds for one business (no Chapa subaccount).
@immutable
class OwedBusiness {
  const OwedBusiness({
    required this.businessId,
    required this.businessName,
    required this.earnedETB,
    required this.paidOutETB,
    required this.owedETB,
    required this.onHoldETB,
    this.bankName,
    this.accountName,
    this.accountNumber,
  });

  final String businessId;
  final String businessName;
  final double earnedETB;
  final double paidOutETB;

  /// Still to send. Negative when a refund came after a payout.
  final double owedETB;

  /// Waiting for the visit, or for a no-show's dispute day to pass.
  final double onHoldETB;
  final String? bankName;
  final String? accountName;
  final String? accountNumber;

  bool get hasAccount => accountNumber != null;

  factory OwedBusiness.fromApi(Map<String, dynamic> json) {
    final account = json['payoutAccount'] as Map<String, dynamic>?;
    return OwedBusiness(
      businessId: json['businessId'] as String,
      businessName: json['businessName'] as String,
      earnedETB: parseDouble(json['earnedETB']),
      paidOutETB: parseDouble(json['paidOutETB']),
      owedETB: parseDouble(json['owedETB']),
      onHoldETB: parseDouble(json['onHoldETB']),
      bankName: account?['bankName'] as String?,
      accountName: account?['accountName'] as String?,
      accountNumber: account?['accountNumber'] as String?,
    );
  }
}

/// What the admin Payments screen needs; [AdminApi] in the app, a fake in
/// tests.
abstract interface class AdminPaymentsSource {
  Future<List<AdminRefund>> failedRefunds();
  Future<List<AdminDispute>> openDisputes();
  Future<List<OwedBusiness>> owed();
  Future<List<AdminPayment>> payments({String? query});
  Future<void> retryRefund(String id);
  Future<void> resolveRefund(String id, String note);
  Future<void> decideDispute(
    String id, {
    required bool refund,
    required String note,
  });
  Future<void> recordPayout({
    required String businessId,
    required double amountETB,
    required String reference,
    String? note,
  });
}
