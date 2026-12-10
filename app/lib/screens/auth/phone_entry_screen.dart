import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../services/auth_service.dart';
import '../../services/api_client.dart';
import '../../services/links.dart';
import '../../widgets/auth_widgets.dart';
import 'otp_screen.dart';
import '../../widgets/app_page_route.dart';

class PhoneEntryScreen extends StatefulWidget {
  const PhoneEntryScreen({super.key, this.reason, this.onSignedIn});

  /// Why an account is needed right now, e.g. "Sign in to book". Shown as
  /// the title; defaults to "Enter your phone".
  final String? reason;

  /// Called once signed in (and named, for a new account), instead of going
  /// to the home screen. See `requireSignIn`.
  final VoidCallback? onSignedIn;

  @override
  State<PhoneEntryScreen> createState() => _PhoneEntryScreenState();
}

class _PhoneEntryScreenState extends State<PhoneEntryScreen> {
  final _phoneCtrl = TextEditingController();
  final _auth = AuthService.instance;

  String? _error;
  bool _sending = false;

  bool get _isValid =>
      _phoneCtrl.text.length == 9 &&
      (_phoneCtrl.text.startsWith('9') || _phoneCtrl.text.startsWith('7'));

  Future<void> _continue() async {
    setState(() => _error = null);

    final local = _phoneCtrl.text.trim();
    if (local.length != 9 ||
        !(local.startsWith('9') || local.startsWith('7'))) {
      setState(
        () => _error =
            'Enter a valid Ethiopian mobile number (9 digits, starting with 9 or 7).',
      );
      return;
    }

    final e164 = AuthService.normalizeEthiopianPhone(local);
    if (e164 == null) {
      setState(() => _error = 'That number doesn\'t look right. Please check.');
      return;
    }

    setState(() => _sending = true);
    try {
      final mockDelivery = await _auth.sendOtp(e164);
      if (!mounted) return;
      Navigator.of(context).push(
        AppPageRoute<void>(
          builder: (_) => OtpScreen(
            phoneE164: e164,
            mockDelivery: mockDelivery,
            onSignedIn: widget.onSignedIn,
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error.code == 'NETWORK_ERROR'
            ? 'Can\'t connect right now. Check your internet and try again.'
            : error.message,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'We couldn\'t send the code. Please try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      showBack: true,
      footer: AuthPrimaryButton(
        label: 'Send Code',
        loading: _sending,
        onPressed: _isValid && !_sending ? _continue : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthTitle(
            title: widget.reason ?? 'Enter your phone',
            subtitle:
                'We\'ll send a 6-digit code to verify your number. Standard SMS rates may apply.',
          ),
          const SizedBox(height: 32),
          EthiopianPhoneField(
            controller: _phoneCtrl,
            errorText: _error,
            enabled: !_sending,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
              setState(() {});
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(
                Icons.lock_outline_rounded,
                size: 16,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Your number stays private. We only use it for booking confirmations.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // Consent at the moment an account is made (it used to sit on the
          // welcome screen, which guests no longer see).
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'By continuing you agree to the ',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              _LegalLink(
                label: 'Terms of Service',
                onTap: () => openLink(context, legalUri('terms')),
              ),
              const Text(
                ' and ',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              _LegalLink(
                label: 'Privacy Policy',
                onTap: () => openLink(context, legalUri('privacy')),
              ),
              const Text(
                '.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegalLink extends StatelessWidget {
  const _LegalLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.primary,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
          ),
        ),
      ),
    );
  }
}
