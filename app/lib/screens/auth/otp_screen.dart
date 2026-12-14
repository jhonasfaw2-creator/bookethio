import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:smart_auth/smart_auth.dart';

import '../../design_system/app_colors.dart';
import '../../design_system/app_motion.dart';
import '../../design_system/widgets/pen_loader.dart';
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
  final TextEditingController _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    _startCooldown();
    _listenForSms();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    if (_listening) SmartAuth.instance.removeUserConsentApiListener();
    _code.dispose();
    super.dispose();
  }

  bool _listening = false;

  /// Android: when the code's text arrives, the system asks "Allow BOTA to
  /// read this message?"; one tap fills the code and checks it (Google's
  /// SMS User Consent API: no SMS permission, no change to the message).
  /// iPhone fills it from the keyboard (the field's one-time-code hint).
  Future<void> _listenForSms() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _listening = true;
    final SmartAuthResult<SmartAuthSms> r = await SmartAuth.instance
        .getSmsWithUserConsentApi(matcher: r'\b\d{6}\b');
    _listening = false;
    final String? code = r.data?.code;
    if (!mounted || !r.isSuccess || code == null || _verifying) return;
    _code.text = code;
    _verify(code);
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
      if (!_listening) _listenForSms();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            mockDelivery
                ? 'A new code is in the server log.'
                : 'We sent a new code.',
          ),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _resending = false;
        _errorMessage = 'We couldn\'t send a new code. Try again in a moment.';
        _errorKind = OtpErrorKind.network;
      });
    }
  }

  /// "+251 911 234 567".
  String get _shownPhone {
    final String p = widget.phoneE164;
    if (!p.startsWith('+251') || p.length != 13) return p;
    return '+251 ${groupPhoneDigits(p.substring(4))}';
  }

  @override
  Widget build(BuildContext context) {
    const TextStyle small = TextStyle(
      fontSize: 14,
      height: 20 / 14,
      color: AppColors.textSecondary,
    );
    final bool canResend = _cooldown <= 0 && !_resending;
    return AuthScaffold(
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthTitle(
            title: 'Enter the code',
            subtitle: widget.mockDelivery
                ? 'Test mode: no text message is sent. The code is in the '
                      'server log. It works for 5 minutes.'
                : 'We texted a 6-digit code to $_shownPhone. It works for '
                      '5 minutes.',
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: _verifying ? null : () => Navigator.maybePop(context),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: AppColors.textPrimary,
            ),
            child: const Text(
              'Wrong number? Change it',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          const SizedBox(height: 20),
          OtpInput(
            controller: _code,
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
          const SizedBox(height: 20),
          AnimatedSwitcher(
            duration: AppMotion.durationOf(context, AppMotion.base),
            child: _verifying
                ? const Row(
                    key: ValueKey<String>('checking'),
                    children: [
                      PenLoader(size: 22, semanticsLabel: 'Checking the code'),
                      SizedBox(width: 10),
                      Text('Checking the code…', style: small),
                    ],
                  )
                : _errorMessage != null
                ? AuthBanner(
                    key: const ValueKey<String>('error'),
                    message: _errorMessage!,
                    kind: _errorKind == OtpErrorKind.expired
                        ? AuthBannerKind.warning
                        : AuthBannerKind.error,
                  )
                : Row(
                    key: const ValueKey<String>('resend'),
                    children: [
                      const Text('No code?', style: small),
                      const SizedBox(width: 6),
                      if (canResend)
                        TextButton(
                          onPressed: _resend,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 40),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: AppColors.textPrimary,
                          ),
                          child: const Text(
                            'Send a new one',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        )
                      else
                        Text(
                          _resending
                              ? 'Sending…'
                              : 'Send a new one in 0:${_cooldown.toString().padLeft(2, '0')}',
                          style: small.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
