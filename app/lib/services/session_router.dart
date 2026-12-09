import '../models/auth_models.dart';

/// Where a person belongs, given their session.
enum SessionDestination {
  welcome,
  chooseAccountType,
  customerHome,
  providerHome,
  adminHome,
}

/// Returning users go straight home; only a new user (the server's
/// `isNewUser`) sees account setup. A provider without a business is sent
/// on to business setup by the provider home itself.
SessionDestination destinationFor(AuthSession? session) {
  if (session == null) return SessionDestination.welcome;
  if (session.isNewUser) return SessionDestination.chooseAccountType;
  switch (session.accountType) {
    case AccountType.customer:
      return SessionDestination.customerHome;
    case AccountType.provider:
      return SessionDestination.providerHome;
    case AccountType.admin:
      return SessionDestination.adminHome;
  }
}
