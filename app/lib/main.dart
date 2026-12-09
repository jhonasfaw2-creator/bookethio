import 'package:flutter/material.dart';

import 'design_system/app_theme.dart';
import 'services/auth_service.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/provider_root_shell.dart';
import 'screens/admin/admin_root_shell.dart';
import 'screens/session_home.dart';
import 'screens/tab_screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Restore any persisted session before the first frame.
  await AuthService.instance.restoreSession();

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
      MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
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
        '/welcome': (_) => const WelcomeScreen(),
      },
      home: sessionHome(AuthService.instance.session),
    );
  }
}
