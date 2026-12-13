import 'package:flutter/material.dart';
import '../../models/auth_models.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../widgets/auth_widgets.dart';
import '../../design_system/widgets/grouped_fields.dart';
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

  @override
  void initState() {
    super.initState();
    // Typing clears an earlier error and wakes the button.
    _nameCtrl.addListener(() => setState(() => _nameError = null));
  }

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
          const AuthTitle(
            title: 'What\'s your name?',
            subtitle:
                'So businesses know who\'s coming. You can change it any time.',
          ),
          const SizedBox(height: 28),

          GroupedFields(
            errorText: _nameError,
            fields: [
              GroupedField(
                label: 'Your name',
                controller: _nameCtrl,
                hint: widget.accountType == AccountType.provider
                    ? 'e.g. Selam Barbershop'
                    : 'e.g. Selam Tesfaye',
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.name],
                onSubmitted: (_) {
                  if (_canContinue && !_saving) _finish();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
