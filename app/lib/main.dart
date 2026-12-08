import 'package:flutter/material.dart';

import 'design_system/app_theme.dart';
import 'models/auth_models.dart';
import 'services/auth_service.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/root_shell.dart';
import 'screens/provider_root_shell.dart';
import 'screens/admin/admin_root_shell.dart';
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

  void _handleLocaleChanged(Locale locale) {
    setState(() => _locale = locale);
  }

  Widget _entryScreen() {
    final session = AuthService.instance.session;
    if (session == null) return const WelcomeScreen();

    switch (session.accountType) {
      case AccountType.provider:
        return const ProviderRootShell();
      case AccountType.admin:
        return const AdminRootShell();
      case AccountType.customer:
        return const RootShell();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ethio Booking',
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
      home: _entryScreen(),
    );
  }
}
