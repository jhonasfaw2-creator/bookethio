import 'package:flutter/material.dart';
import '../../design_system/app_colors.dart';
import '../../models/auth_models.dart';
import '../../widgets/auth_widgets.dart';
import 'profile_setup_screen.dart';
import '../../widgets/app_page_route.dart';

class AccountTypeScreen extends StatefulWidget {
  final String phoneE164;

  const AccountTypeScreen({super.key, required this.phoneE164});

  @override
  State<AccountTypeScreen> createState() => _AccountTypeScreenState();
}

class _AccountTypeScreenState extends State<AccountTypeScreen> {
  AccountType? _selected;

  void _continue() {
    if (_selected == null) return;
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => ProfileSetupScreen(
          phoneE164: widget.phoneE164,
          accountType: _selected!,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      showBack: true,
      footer: AuthPrimaryButton(
        label: 'Continue',
        onPressed: _selected != null ? _continue : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AuthTitle(
            title: 'How will you use BookEthio?',
            subtitle:
                'You can switch later, but this tailors your starting experience.',
          ),
          const SizedBox(height: 28),
          _AccountTypeCard(
            type: AccountType.customer,
            selected: _selected == AccountType.customer,
            icon: Icons.person_rounded,
            onTap: () => setState(() => _selected = AccountType.customer),
          ),
          const SizedBox(height: 14),
          _AccountTypeCard(
            type: AccountType.provider,
            selected: _selected == AccountType.provider,
            icon: Icons.storefront_rounded,
            onTap: () => setState(() => _selected = AccountType.provider),
          ),
        ],
      ),
    );
  }
}

class _AccountTypeCard extends StatelessWidget {
  final AccountType type;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;

  const _AccountTypeCard({
    required this.type,
    required this.selected,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : AppColors.background,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                color: selected ? AppColors.onPrimary : AppColors.primary,
                size: 26,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    type.label,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    type.description,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? AppColors.primary : Colors.transparent,
                border: Border.all(
                  color: selected ? AppColors.primary : AppColors.borderStrong,
                  width: 1.8,
                ),
              ),
              child: selected
                  ? const Icon(
                      Icons.check,
                      size: 14,
                      color: AppColors.onPrimary,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
