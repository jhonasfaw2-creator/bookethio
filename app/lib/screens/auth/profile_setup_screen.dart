import 'package:flutter/material.dart';
import '../../design_system/app_colors.dart';
import '../../models/auth_models.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../widgets/auth_widgets.dart';
import '../root_shell.dart';
import '../admin/admin_root_shell.dart';
import '../provider_onboarding_screen.dart';
import '../../widgets/app_page_route.dart';

class ProfileSetupScreen extends StatefulWidget {
  final String phoneE164;
  final AccountType accountType;

  /// Called once the name is saved, instead of going to the home screen. See
  /// `requireSignIn`.
  final VoidCallback? onDone;

  const ProfileSetupScreen({
    super.key,
    required this.phoneE164,
    required this.accountType,
    this.onDone,
  });

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _nameCtrl = TextEditingController();
  final _auth = AuthService.instance;

  String? _nameError;
  bool _saving = false;

  bool get _canContinue => _nameCtrl.text.trim().length >= 2;

  Future<void> _finish() async {
    final name = _nameCtrl.text.trim();
    if (name.length < 2) {
      setState(
        () => _nameError = 'Please enter your name (at least 2 characters).',
      );
      return;
    }
    setState(() {
      _nameError = null;
      _saving = true;
    });

    final AuthSession session;
    try {
      session = await _auth.completeProfile(
        e164Phone: widget.phoneE164,
        accountType: widget.accountType,
        name: name,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _nameError = e.message;
      });
      return;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (widget.onDone != null) {
      widget.onDone!();
      return;
    }
    _routeAfterAuth(session);
  }

  /// Sends the newly-authenticated user into the correct shell and clears
  /// the entire auth stack — no way to back into Welcome / OTP / Profile.
  void _routeAfterAuth(AuthSession session) {
    final Widget destination;
    switch (session.accountType) {
      case AccountType.provider:
        destination = const ProviderOnboardingScreen();
        break;
      case AccountType.admin:
        destination = const AdminRootShell();
        break;
      case AccountType.customer:
        destination = const RootShell();
        break;
    }

    Navigator.of(context).pushAndRemoveUntil(
      AppPageRoute<void>(builder: (_) => destination),
      (Route<dynamic> route) => false,
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      showBack: true,
      footer: AuthPrimaryButton(
        label: 'Continue',
        loading: _saving,
        onPressed: _canContinue && !_saving ? _finish : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthTitle(
            title: 'What\'s your name?',
            subtitle:
                'So businesses know who\'s coming. You can change it any time.',
          ),
          const SizedBox(height: 32),

          const Text(
            'Your name',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) {
              if (_nameError != null) {
                setState(() => _nameError = null);
              }
              setState(() {});
            },
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: widget.accountType == AccountType.provider
                  ? 'e.g. Selam Barbershop'
                  : 'e.g. Selam Tesfaye',
              hintStyle: const TextStyle(
                fontSize: 14,
                color: AppColors.textPlaceholder,
              ),
              filled: true,
              fillColor: AppColors.surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 16,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: _nameError == null
                      ? AppColors.border
                      : AppColors.error,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: _nameError == null
                      ? AppColors.primary
                      : AppColors.error,
                  width: 1.6,
                ),
              ),
            ),
          ),
          if (_nameError != null) ...[
            const SizedBox(height: 6),
            Text(
              _nameError!,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.error,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
