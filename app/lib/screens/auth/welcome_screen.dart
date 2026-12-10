import 'package:flutter/material.dart';
import '../../design_system/app_colors.dart';
import '../../widgets/auth_widgets.dart';
import 'phone_entry_screen.dart';
import '../../widgets/app_page_route.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const Spacer(flex: 2),

              // ── Brand block ─────────────────────────────────────────
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(
                  Icons.event_available_rounded,
                  size: 52,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'Welcome to BookEthio',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Discover and book trusted services across Ethiopia — '
                'barbers, salons, clinics, and more.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AppColors.textSecondary,
                ),
              ),

              const Spacer(flex: 3),

              // ── Actions ─────────────────────────────────────────────
              AuthPrimaryButton(
                label: 'Continue with Phone',
                onPressed: () {
                  Navigator.of(context).push(
                    AppPageRoute<void>(
                      builder: (_) => const PhoneEntryScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              AuthSecondaryButton(
                label: 'I already have an account',
                onPressed: () {
                  Navigator.of(context).push(
                    AppPageRoute<void>(
                      builder: (_) => const PhoneEntryScreen(isLogin: true),
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),

              const Text(
                'By continuing you agree to BookEthio\'s Terms of Service '
                'and Privacy Policy.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
