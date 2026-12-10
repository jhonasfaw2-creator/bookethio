import 'dart:async';

import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../models/auth_models.dart';
import '../../services/auth_service.dart';
import '../../widgets/auth_widgets.dart';
import 'profile_setup_screen.dart';
import '../session_home.dart';
import '../../widgets/app_page_route.dart';

class OtpScreen extends StatefulWidget {
  final String phoneE164;
  final bool mockDelivery;

  /// Called once signed in (and named, for a new account), instead of going
  /// to the home screen. See `requireSignIn`.
  final VoidCallback? onSignedIn;

  const OtpScreen({
    super.key,
    required this.phoneE164,
    this.mockDelivery = false,
    this.onSignedIn,
  });

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _auth = AuthService.instance;

  bool _verifying = false;
  bool _resending = false;
  OtpErrorKind? _errorKind;
  String? _errorMessage;

  int _cooldown = 30;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  void _startCooldown() {
    _cooldown = 30;
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _cooldown -= 1);
      if (_cooldown <= 0) t.cancel();
    });
  }

  Future<void> _verify(String code) async {
    setState(() {
      _verifying = true;
      _errorKind = null;
      _errorMessage = null;
    });

    final result = await _auth.verifyOtp(
      e164Phone: widget.phoneE164,
      code: code,
    );

    if (!mounted) return;
    setState(() => _verifying = false);

    if (result.success) {
      // Returning people carry on; a new account is asked only its name.
      // Everyone starts as a customer: a business is added later from
      // "List your business", like Airbnb's "Switch to hosting".
      final session = _auth.session;
      if (session == null || session.isNewUser) {
        Navigator.of(context).pushReplacement(
          AppPageRoute<void>(
            builder: (_) => ProfileSetupScreen(
              phoneE164: widget.phoneE164,
              accountType: AccountType.customer,
              onDone: widget.onSignedIn,
            ),
          ),
        );
      } else if (widget.onSignedIn != null) {
        widget.onSignedIn!();
      } else {
        Navigator.of(context).pushAndRemoveUntil(
          AppPageRoute<void>(builder: (_) => sessionHome(session)),
          (Route<dynamic> route) => false,
        );
      }
    } else {
      setState(() {
        _errorKind = result.errorKind;
        _errorMessage = result.errorMessage;
      });
    }
  }

  Future<void> _resend() async {
    if (_cooldown > 0 || _resending) return;
    setState(() {
      _resending = true;
      _errorKind = null;
      _errorMessage = null;
    });
    try {
      final mockDelivery = await _auth.sendOtp(widget.phoneE164);
      if (!mounted) return;
      setState(() => _resending = false);
      _startCooldown();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            mockDelivery
                ? 'Development OTP printed in the backend terminal.'
                : 'A new code was sent to your phone.',
          ),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _resending = false;
        _errorMessage =
            'Could not send a new code. Please try again in a moment.';
        _errorKind = OtpErrorKind.network;
      });
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maskedPhone = widget.phoneE164.length >= 6
        ? '${widget.phoneE164.substring(0, 7)}••••'
              '${widget.phoneE164.substring(widget.phoneE164.length - 2)}'
        : widget.phoneE164;

    return AuthScaffold(
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthTitle(
            title: 'Enter the 6-digit code',
            subtitle: widget.mockDelivery
                ? 'Development mode: the OTP is printed in the backend terminal. It is valid for 2 minutes.'
                : 'Check your SMS. The code is valid for 2 minutes.',
          ),
          const SizedBox(height: 10),
          Text(
            'Sent to $maskedPhone',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 28),

          OtpInput(
            enabled: !_verifying,
            hasError:
                _errorKind == OtpErrorKind.invalid ||
                _errorKind == OtpErrorKind.expired,
            onCompleted: (code) {
              if (_verifying) return;
              _verify(code);
            },
            onChanged: (_) {
              if (_errorKind != null) {
                setState(() {
                  _errorKind = null;
                  _errorMessage = null;
                });
              }
            },
          ),

          if (_verifying) ...[
            const SizedBox(height: 20),
            const Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                ),
                SizedBox(width: 10),
                Text(
                  'Verifying...',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],

          if (_errorMessage != null) ...[
            const SizedBox(height: 20),
            AuthBanner(
              message: _errorMessage!,
              kind: _errorKind == OtpErrorKind.expired
                  ? AuthBannerKind.warning
                  : AuthBannerKind.error,
            ),
          ],

          const SizedBox(height: 28),

          Row(
            children: [
              const Text(
                'Didn\'t get a code?',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(width: 6),
              TextButton(
                onPressed: (_cooldown == 0 && !_resending) ? _resend : null,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _resending
                      ? 'Sending...'
                      : _cooldown > 0
                      ? 'Resend in ${_cooldown}s'
                      : 'Resend code',
                  style: TextStyle(
                    fontSize: 13,
                    color: (_cooldown == 0 && !_resending)
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (widget.mockDelivery) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.infoSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.tips_and_updates_outlined,
                    size: 18,
                    color: AppColors.onInfoSoft,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Test mode: no SMS was sent. Ask the BookEthio team for the code.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.onInfoSoft,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
