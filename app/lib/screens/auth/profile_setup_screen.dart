import 'package:flutter/material.dart';
import '../../design_system/app_colors.dart';
import '../../models/auth_models.dart';
import '../../services/auth_service.dart';
import '../../widgets/auth_widgets.dart';
import '../root_shell.dart';
import '../admin/admin_root_shell.dart';
import '../provider_onboarding_screen.dart';
import '../../widgets/app_page_route.dart';

class ProfileSetupScreen extends StatefulWidget {
  final String phoneE164;
  final AccountType accountType;

  const ProfileSetupScreen({
    super.key,
    required this.phoneE164,
    required this.accountType,
  });

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _nameCtrl = TextEditingController();
  final _auth = AuthService.instance;

  String? _nameError;
  String? _photoPath;
  bool _saving = false;

  bool get _canContinue => _nameCtrl.text.trim().length >= 2;

  Future<void> _finish() async {
    final name = _nameCtrl.text.trim();
    if (name.length < 2) {
      setState(() => _nameError =
          'Please enter your name (at least 2 characters).');
      return;
    }
    setState(() {
      _nameError = null;
      _saving = true;
    });

   final session = await _auth.completeProfile(
  e164Phone: widget.phoneE164,
  accountType: widget.accountType,
  name: name,
  photoUrl: _photoPath,
);
    if (!mounted) return;
    setState(() => _saving = false);
    _showDoneDialog(session);
  }

  void _showDoneDialog(AuthSession session) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Column(
          children: [
            Icon(Icons.check_circle_rounded,
                color: AppColors.success, size: 56),
            SizedBox(height: 12),
            Text(
              'You\'re all set!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
        content: Text(
          session.accountType == AccountType.provider
              ? 'Next, you\'ll set up your business profile so customers can find you.'
              : 'Start discovering trusted services near you.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
            height: 1.5,
          ),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _routeAfterAuth(session);
              },
              child: const Text(
                'Continue',
                style: TextStyle(
                  color: AppColors.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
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

  void _pickPhoto() {
    // TODO: Wire real image_picker later.
    setState(() {
      _photoPath = _photoPath == null ? 'mock://photo.jpg' : null;
    });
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
        label: 'Finish Setup',
        loading: _saving,
        onPressed: _canContinue && !_saving ? _finish : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthTitle(
            title: widget.accountType == AccountType.provider
                ? 'Set up your provider profile'
                : 'Set up your profile',
            subtitle:
                'This is how you\'ll appear on BookEthio. You can update it anytime.',
          ),
          const SizedBox(height: 32),

          Center(
            child: GestureDetector(
              onTap: _pickPhoto,
              child: Stack(
                children: [
                  Container(
                    width: 108,
                    height: 108,
                    decoration: BoxDecoration(
                      color: _photoPath != null
                          ? AppColors.primarySoft
                          : AppColors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _photoPath != null
                            ? AppColors.primary
                            : AppColors.border,
                        width: 1.6,
                      ),
                    ),
                    child: Icon(
                      _photoPath != null
                          ? Icons.person
                          : Icons.add_a_photo_outlined,
                      size: 40,
                      color: _photoPath != null
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.surface,
                          width: 3,
                        ),
                      ),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        size: 16,
                        color: AppColors.onPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              _photoPath == null
                  ? 'Add a profile photo (optional)'
                  : 'Photo added — tap to remove',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ),

          const SizedBox(height: 32),

          const Text(
            'Full Name',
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