# BOTA app

The Flutter app for customers, providers and admins. Each person sees the side that matches their role. The app talks only to the API in [../backend](../backend). How it fits together is in [../docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md#the-app).

## Requirements

- Flutter 3.50 (stable)
- The backend running locally (see [../backend/README.md](../backend/README.md))
- For Android: Android SDK, plus a phone with USB debugging or an emulator

## Run

```bash
flutter pub get

# Android emulator (the host computer is 10.0.2.2)
flutter run --dart-define=API_URL=http://10.0.2.2:3000

# Phone over USB: forward the phone's port 3000 to this computer
adb reverse tcp:3000 tcp:3000
flutter run --dart-define=API_URL=http://localhost:3000

# Browser
flutter run -d chrome --dart-define=API_URL=http://localhost:3000
```

The backend must list the web origin in `CORS_ORIGINS` for the browser build.

With `SMS_PROVIDER=mock` (the default) the backend sends no SMS and writes the login code to its log:

```bash
docker compose logs api | grep "mock SMS"
```

Run that from `backend/`.

## Push notifications

Push needs `android/app/google-services.json` from the project's Firebase console. The file is not in git. Without it the app still runs, with no push.

## Test and check

```bash
flutter test       # widget and unit tests
flutter analyze    # expect only the material_ui deprecation notes
dart format .
```

## Code layout

| Folder | Contents |
|---|---|
| `lib/config/` | Server address (`API_URL`), support email |
| `lib/design_system/` | Colours, type, motion, theme |
| `lib/models/` | Data parsed from the API, and pure rules such as deposit and no-show timing |
| `lib/services/` | HTTP client with token refresh, sign-in, session storage, push, deep links |
| `lib/screens/` | Customer screens, `provider_*.dart`, `admin/`, `auth/` |
| `lib/widgets/` | Shared parts of screens |
| `test/` | Tests; screens get fake data sources, never the network |

The app ID is still `com.example.ethio_booking`. It changes once the final name is chosen, because store IDs can't be changed after release.
