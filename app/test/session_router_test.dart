import 'package:ethio_booking/models/auth_models.dart';
import 'package:ethio_booking/services/session_router.dart';
import 'package:flutter_test/flutter_test.dart';

AuthSession _session(AccountType type, {bool isNew = false}) => AuthSession(
  userId: 'u1',
  phoneNumber: '+251911000001',
  accountType: type,
  isNewUser: isNew,
);

void main() {
  test('no session goes to the welcome screen', () {
    expect(destinationFor(null), SessionDestination.welcome);
  });

  test(
    'a new user chooses an account type, even though the role reads customer',
    () {
      expect(
        destinationFor(_session(AccountType.customer, isNew: true)),
        SessionDestination.chooseAccountType,
      );
    },
  );

  test('returning users go straight to their own home', () {
    expect(
      destinationFor(_session(AccountType.customer)),
      SessionDestination.customerHome,
    );
    expect(
      destinationFor(_session(AccountType.provider)),
      SessionDestination.providerHome,
    );
    expect(
      destinationFor(_session(AccountType.admin)),
      SessionDestination.adminHome,
    );
  });
}
