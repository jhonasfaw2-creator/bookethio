import 'package:ethio_booking/models/auth_models.dart';
import 'package:ethio_booking/services/session_router.dart';
import 'package:ethio_booking/services/side_preference.dart';
import 'package:flutter_test/flutter_test.dart';

AuthSession _session(AccountType type, {bool isNew = false}) => AuthSession(
  userId: 'u1',
  phoneNumber: '+251911000001',
  accountType: type,
  isNewUser: isNew,
);

void main() {
  test('no session browses as a guest: straight to the customer home', () {
    expect(destinationFor(null), SessionDestination.customerHome);
  });

  test('a code confirmed but no name yet: asked only the name', () {
    expect(
      destinationFor(_session(AccountType.customer, isNew: true)),
      SessionDestination.askName,
    );
  });

  test('returning users go straight to their own home', () {
    expect(
      destinationFor(_session(AccountType.customer)),
      SessionDestination.customerHome,
    );
    expect(
      destinationFor(_session(AccountType.provider)),
      SessionDestination.providerHome,
    );
    // A business owner who last used the booking side opens there.
    expect(
      destinationFor(_session(AccountType.provider), lastSide: AppSide.booking),
      SessionDestination.customerHome,
    );
    expect(
      destinationFor(_session(AccountType.admin)),
      SessionDestination.adminHome,
    );
  });
}
