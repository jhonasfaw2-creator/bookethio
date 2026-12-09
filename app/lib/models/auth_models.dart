import '../services/media_url.dart';
import 'package:flutter/foundation.dart';

// -----------------------------------------------------------------------------
// ACCOUNT TYPE
// -----------------------------------------------------------------------------
enum AccountType { customer, provider, admin }

extension AccountTypeX on AccountType {
  String get label {
    switch (this) {
      case AccountType.customer:
        return 'Customer';
      case AccountType.provider:
        return 'Service Provider';
      case AccountType.admin:
        return 'Administrator';
    }
  }

  String get description {
    switch (this) {
      case AccountType.customer:
        return 'Book services from trusted providers near you.';
      case AccountType.provider:
        return 'List your business and manage bookings.';
      case AccountType.admin:
        return 'Manage the platform.';
    }
  }

  String get apiValue {
    switch (this) {
      case AccountType.customer:
        return 'CUSTOMER';
      case AccountType.provider:
        return 'PROVIDER';
      case AccountType.admin:
        return 'ADMIN';
    }
  }

  static AccountType fromApi(String value) {
    switch (value) {
      case 'PROVIDER':
        return AccountType.provider;
      case 'ADMIN':
        return AccountType.admin;
      case 'CUSTOMER':
      default:
        return AccountType.customer;
    }
  }
}

// -----------------------------------------------------------------------------
// AUTH SESSION
// -----------------------------------------------------------------------------
@immutable
class AuthSession {
  final String userId;
  final String phoneNumber;
  final AccountType accountType;
  final String? displayName;
  final String? photoPath;
  final bool isNewUser;
  final String? accessToken;
  final String? refreshToken;

  const AuthSession({
    required this.userId,
    required this.phoneNumber,
    required this.accountType,
    this.displayName,
    this.photoPath,
    this.isNewUser = false,
    this.accessToken,
    this.refreshToken,
  });

  AuthSession copyWith({
    String? displayName,
    String? photoPath,
    String? accessToken,
    String? refreshToken,
    bool? isNewUser,
    bool clearPhoto = false,
  }) => AuthSession(
    userId: userId,
    phoneNumber: phoneNumber,
    accountType: accountType,
    displayName: displayName ?? this.displayName,
    photoPath: clearPhoto ? null : photoPath ?? this.photoPath,
    isNewUser: isNewUser ?? this.isNewUser,
    accessToken: accessToken ?? this.accessToken,
    refreshToken: refreshToken ?? this.refreshToken,
  );

  factory AuthSession.fromApi(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>;
    final tokens = json['tokens'] as Map<String, dynamic>?;
    return AuthSession(
      userId: user['id'] as String,
      phoneNumber: user['phone'] as String,
      accountType: AccountTypeX.fromApi(user['role'] as String),
      displayName: user['name'] as String?,
      photoPath: mediaUrl(user['photoUrl'] as String?),
      isNewUser: (user['isNewUser'] as bool?) ?? false,
      accessToken: tokens?['accessToken'] as String?,
      refreshToken: tokens?['refreshToken'] as String?,
    );
  }
}

// -----------------------------------------------------------------------------
// OTP RESULT
// -----------------------------------------------------------------------------
enum OtpErrorKind { invalid, expired, network, cooldown }

class OtpVerifyResult {
  final bool success;
  final String? errorMessage;
  final OtpErrorKind? errorKind;

  const OtpVerifyResult({
    required this.success,
    this.errorMessage,
    this.errorKind,
  });

  const OtpVerifyResult.ok() : this(success: true);

  const OtpVerifyResult.invalid()
    : this(
        success: false,
        errorMessage: 'That code doesn\'t match. Please check and try again.',
        errorKind: OtpErrorKind.invalid,
      );

  const OtpVerifyResult.expired()
    : this(
        success: false,
        errorMessage: 'This code has expired. Tap "Resend" to get a new one.',
        errorKind: OtpErrorKind.expired,
      );

  const OtpVerifyResult.networkError()
    : this(
        success: false,
        errorMessage:
            'We couldn\'t reach the server. Check your connection and try again.',
        errorKind: OtpErrorKind.network,
      );
}
