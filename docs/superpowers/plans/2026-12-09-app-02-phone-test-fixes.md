# App wiring 2: fixes from the two-phone test

**Goal:** fix what the first two-phone test (provider on the S20, customer on the M13) turned up.

**Found on the phones:**
1. A new business ("Test 2", in Sarbet) didn't show on the customer's home screen. The home screen always starts filtered to Bole.
2. Opening a business showed "Closed today" and then a red `RangeError`. The business page never loads its open times, and the times section reads `days[0]` from an empty list.
3. The customer's profile tab:
   - It showed a built-in sample customer ("Hanna"), not the signed-in person.
   - Its two "Business dashboard" items opened the provider screens for a customer account, which the server refuses.
4. "Edit Profile" did nothing.

**Architecture:**
- No backend change. `POST /auth/complete-profile` already:
  - updates the name of a returning user
  - lets a `CUSTOMER` upgrade to `PROVIDER`
  - never grants `ADMIN`
  - tested in `complete-profile.test.ts`
- The app calls it for both "Edit profile" and "List your business".

## References

| Decision | Source | What it says |
|---|---|---|
| One account can both book and run a business, with a switch between the two | [Airbnb Help, article 3546](https://www.airbnb.com/help/article/3546) | In the app: Profile → Hosting → "Switch to hosting"; back with "Switch to traveling". Many hosts also book as guests |
| Home starts on the whole city | No public source needed | A business outside the default area was invisible until the customer changed the area |

## Tasks

1. **Home:**
   - Add a `DeliveryArea.all` area ("All of Addis Ababa") as the first choice and the default.
   - `DeliveryArea.queryValue` is null for it, so no location filter is sent.
   - Test: `delivery_area_test.dart`.
2. **Business page:**
   - Load the open times for the first service with the catalog. A failed load still shows the page, without times.
   - `AvailabilitySection` with no days shows "No open times in the next two weeks" instead of crashing.
   - Test: `availability_section_test.dart` (widget).
3. **Profile tab:**
   - Show the real person: `CustomerModel.fromSession(AuthSession)`. Test: `customer_model_test.dart`.
   - Remove the DEMO item.
   - "List your business" upgrades the account through `AuthService.becomeProvider()`, then opens business setup.
   - "Edit Profile" opens a name dialog and calls `AuthService.updateName(name)` (2–60 characters, as the server requires).
4. **Provider Business tab:**
   - Add "Switch to booking", which opens the customer home.
   - Add "Sign out".
5. **Docs:** add a progress-log line to the README.
