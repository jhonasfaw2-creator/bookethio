import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../services/auth_service.dart';
import '../../services/api_client.dart';
import '../../widgets/auth_widgets.dart';
import 'otp_screen.dart';
import '../../widgets/app_page_route.dart';

class PhoneEntryScreen extends StatefulWidget {
  final bool isLogin;
  const PhoneEntryScreen({super.key, this.isLogin = false});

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
          builder: (_) =>
              OtpScreen(phoneE164: e164, mockDelivery: mockDelivery),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error.code == 'NETWORK_ERROR'
            ? 'Could not reach the BookEthio server. Check that the backend is running and the device API address is correct.'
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
            title: widget.isLogin ? 'Welcome back' : 'Enter your phone',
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
        ],
      ),
    );
  }
}
