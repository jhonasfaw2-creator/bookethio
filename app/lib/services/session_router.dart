import '../models/auth_models.dart';
import 'side_preference.dart';

/// Where a person belongs, given their session.
enum SessionDestination {
  /// The code was confirmed but the account has no name yet.
  askName,
  customerHome,
  providerHome,
  adminHome,
}

/// No session browses as a guest on the customer home; an account is asked
/// for only when an action needs one (see `requireSignIn`). Returning users
/// go straight to their own home. A provider without a business is sent on
/// to business setup by the provider home itself. A business owner who last
/// used the booking side opens there ([lastSide]).
SessionDestination destinationFor(
  AuthSession? session, {
  AppSide lastSide = AppSide.business,
}) {
  if (session == null) return SessionDestination.customerHome;
  if (session.isNewUser) return SessionDestination.askName;
  switch (session.accountType) {
    case AccountType.customer:
      return SessionDestination.customerHome;
    case AccountType.provider:
      return lastSide == AppSide.booking
          ? SessionDestination.customerHome
          : SessionDestination.providerHome;
    case AccountType.admin:
      return SessionDestination.adminHome;
  }
}
