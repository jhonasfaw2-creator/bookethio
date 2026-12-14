import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../models/auth_models.dart';
import '../../services/auth_service.dart';
import 'admin_overview_screen.dart';
import 'admin_users_screen.dart';
import 'admin_businesses_screen.dart';
import 'admin_bookings_screen.dart';
import 'admin_payments_screen.dart';
import 'admin_categories_screen.dart';
import 'admin_verification_screen.dart';
import 'admin_reports_screen.dart';
import 'admin_settings_screen.dart';
import '../root_shell.dart';
import '../../design_system/bota_icons.dart';

class AdminRootShell extends StatefulWidget {
  const AdminRootShell({super.key});

  @override
  State<AdminRootShell> createState() => _AdminRootShellState();
}

class _AdminRootShellState extends State<AdminRootShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    if (AuthService.instance.session?.accountType != AccountType.admin) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const RootShell()),
          (_) => false,
        );
      });
    }
  }

  static const _destinations = <_AdminDestination>[
    _AdminDestination('Overview', BotaIcons.squaresFour, BotaIcons.squaresFour),
    _AdminDestination('Users', BotaIcons.usersFill, BotaIcons.usersFill),
    _AdminDestination(
      'Businesses',
      BotaIcons.storefrontFill,
      BotaIcons.storefrontFill,
    ),
    _AdminDestination(
      'Bookings',
      BotaIcons.calendarDotsFill,
      BotaIcons.calendarDotsFill,
    ),
    _AdminDestination('Payments', BotaIcons.coinsFill, BotaIcons.coinsFill),
    _AdminDestination('Categories', BotaIcons.tagFill, BotaIcons.tagFill),
    _AdminDestination(
      'Verification',
      BotaIcons.sealCheckFill,
      BotaIcons.sealCheckFill,
    ),
    _AdminDestination(
      'Reports',
      BotaIcons.chartBarFill,
      BotaIcons.chartBarFill,
    ),
    _AdminDestination('Settings', BotaIcons.gearFill, BotaIcons.gearFill),
  ];

  /// In the order of [_destinations].
  static const _screens = <Widget>[
    AdminOverviewScreen(),
    AdminUsersScreen(),
    AdminBusinessesScreen(),
    AdminBookingsScreen(),
    AdminPaymentsScreen(),
    AdminCategoriesScreen(),
    AdminVerificationScreen(),
    AdminReportsScreen(),
    AdminSettingsScreen(),
  ];

  Widget _buildScreen() =>
      _index < _screens.length ? _screens[_index] : _screens.first;

  @override
  Widget build(BuildContext context) {
    final session = AuthService.instance.session;
    if (session?.accountType != AccountType.admin) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 800;

    if (isWide) {
      // Wide layout: NavigationRail + content
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Row(
          children: [
            _AdminRail(
              index: _index,
              destinations: _destinations,
              name: session?.displayName ?? 'Administrator',
              phone: session?.phoneNumber ?? '',
              onSelected: (i) => setState(() => _index = i),
            ),
            const VerticalDivider(width: 1, color: AppColors.border),
            Expanded(child: _buildScreen()),
          ],
        ),
      );
    }

    // Phone layout: content + bottom nav (8 items → show 5 max + "More")
    return Scaffold(
      backgroundColor: AppColors.background,
      body: _buildScreen(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index < 4 ? _index : 4,
        onDestinationSelected: (i) {
          if (i == 4) {
            _showMoreMenu();
          } else {
            setState(() => _index = i);
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(BotaIcons.squaresFour),
            selectedIcon: Icon(BotaIcons.squaresFour),
            label: 'Overview',
          ),
          NavigationDestination(
            icon: Icon(BotaIcons.usersFill),
            selectedIcon: Icon(BotaIcons.usersFill),
            label: 'Users',
          ),
          NavigationDestination(
            icon: Icon(BotaIcons.storefrontFill),
            selectedIcon: Icon(BotaIcons.storefrontFill),
            label: 'Businesses',
          ),
          NavigationDestination(
            icon: Icon(BotaIcons.calendarDotsFill),
            selectedIcon: Icon(BotaIcons.calendarDotsFill),
            label: 'Bookings',
          ),
          NavigationDestination(
            icon: Icon(BotaIcons.dotsThreeFill),
            selectedIcon: Icon(BotaIcons.dotsThreeFill),
            label: 'More',
          ),
        ],
      ),
    );
  }

  void _showMoreMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            for (int i = 4; i < _destinations.length; i++)
              ListTile(
                leading: Icon(
                  _destinations[i].icon,
                  color: _index == i
                      ? AppColors.primary
                      : AppColors.textSecondary,
                ),
                title: Text(
                  _destinations[i].label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: _index == i
                        ? AppColors.primary
                        : AppColors.textPrimary,
                  ),
                ),
                trailing: _index == i
                    ? const Icon(BotaIcons.check, color: AppColors.primary)
                    : null,
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _index = i);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _AdminDestination {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _AdminDestination(this.label, this.icon, this.selectedIcon);
}

// =============================================================================
// NAVIGATION RAIL (wide layout)
// =============================================================================
class _AdminRail extends StatelessWidget {
  final int index;
  final List<_AdminDestination> destinations;
  final ValueChanged<int> onSelected;
  final String name;
  final String phone;

  const _AdminRail({
    required this.index,
    required this.destinations,
    required this.onSelected,
    required this.name,
    required this.phone,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      color: AppColors.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Brand
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      BotaIcons.calendarCheck,
                      color: AppColors.onPrimary,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'BOTA',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'Admin',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Nav items
            for (int i = 0; i < destinations.length; i++)
              _RailItem(
                destination: destinations[i],
                isSelected: i == index,
                onTap: () => onSelected(i),
              ),

            const Spacer(),

            // Admin profile
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.primarySoft,
                      child: const Icon(
                        BotaIcons.userFill,
                        size: 18,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            phone,
                            style: TextStyle(
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  final _AdminDestination destination;
  final bool isSelected;
  final VoidCallback onTap;

  const _RailItem({
    required this.destination,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primarySoft : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              isSelected ? destination.selectedIcon : destination.icon,
              size: 20,
              color: isSelected ? AppColors.primary : AppColors.textSecondary,
            ),
            const SizedBox(width: 12),
            Text(
              destination.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? AppColors.primary : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
