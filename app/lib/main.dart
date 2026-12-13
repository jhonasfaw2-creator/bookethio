import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design_system/app_theme.dart';
import 'design_system/bota_fonts.dart';
import 'services/effects_preference.dart';
import 'services/side_preference.dart';
import 'services/auth_service.dart';
import 'screens/provider_root_shell.dart';
import 'screens/admin/admin_root_shell.dart';
import 'screens/tab_screens.dart';
import 'screens/root_shell.dart';
import 'services/push_service.dart';
import 'services/welcome_preference.dart';
import 'screens/launch/launch_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  // Draw under the system bars, with a light, see-through navigation bar so
  // Android doesn't lay its dark contrast scrim over the floating tab bar.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      systemNavigationBarColor: Color(0x00FFFFFF),
      systemNavigationBarDividerColor: Color(0x00FFFFFF),
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ),
  );

  // Restore any persisted session before the first frame.
  final session = await AuthService.instance.restoreSession();
  await SidePreference.instance.load();
  await WelcomePreference.instance.load();
  await EffectsPreference.instance.load();

  // Push notifications: start Firebase, then register this phone if someone
  // is already signed in. Neither blocks the first frame.
  unawaited(
    PushService.instance.start().then((_) {
      if (session != null && !session.isNewUser) {
        return PushService.instance.accountReady();
      }
    }),
  );

  runApp(const EthioBookingApp());
}

class EthioBookingApp extends StatefulWidget {
  const EthioBookingApp({super.key});

  @override
  State<EthioBookingApp> createState() => _EthioBookingAppState();
}

class _EthioBookingAppState extends State<EthioBookingApp> {
  Locale _locale = AppTheme.defaultLocale;
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    AuthService.instance.sessionEnded.addListener(_onSessionEnded);
  }

  @override
  void dispose() {
    AuthService.instance.sessionEnded.removeListener(_onSessionEnded);
    super.dispose();
  }

  /// The login was refused or the account disabled: back to Welcome, with
  /// the server's reason.
  void _onSessionEnded() {
    final message = AuthService.instance.sessionEnded.value;
    if (message == null) return;
    AuthService.instance.sessionEnded.value = null;
    _navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const RootShell()),
      (Route<dynamic> route) => false,
    );
    _messengerKey.currentState?.showSnackBar(SnackBar(content: Text(message)));
  }

  void _handleLocaleChanged(Locale locale) {
    setState(() => _locale = locale);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ethio Booking',
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: _locale,
      supportedLocales: AppTheme.supportedLocales,
      localizationsDelegates: AppTheme.localizationsDelegates,
      routes: <String, WidgetBuilder>{
        '/search': (_) => const SearchScreen(),
        '/bookings': (_) => const BookingsScreen(),
        '/profile': (_) => ProfileScreen(onLocaleChanged: _handleLocaleChanged),
        '/provider': (_) => const ProviderRootShell(),
        '/admin': (_) => const AdminRootShell(),
      },
      home: const LaunchGate(),
    );
  }
}
