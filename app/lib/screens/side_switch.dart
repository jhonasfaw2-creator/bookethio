import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/widgets/pen_loader.dart';
import '../services/side_preference.dart';
import '../widgets/app_page_route.dart';
import 'provider_root_shell.dart';
import 'root_shell.dart';

/// Moves a business owner between the booking side and their business:
/// the pen-line B writes itself with "Switching to your business", then
/// the other side replaces the whole stack. The choice is remembered, so
/// the app opens on this side next time.
Future<void> switchSide(BuildContext context, AppSide side) async {
  final NavigatorState navigator = Navigator.of(context);
  await SidePreference.instance.save(side);
  await navigator.pushAndRemoveUntil(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (_, _, _) => SideSwitchScreen(side: side),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
    (_) => false,
  );
}

class SideSwitchScreen extends StatefulWidget {
  const SideSwitchScreen({super.key, required this.side});

  final AppSide side;

  @override
  State<SideSwitchScreen> createState() => _SideSwitchScreenState();
}

class _SideSwitchScreenState extends State<SideSwitchScreen> {
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Long enough for the B to write once; short under Reduce motion.
    final Duration hold = AppMotion.reduceMotionOf(context)
        ? const Duration(milliseconds: 400)
        : const Duration(milliseconds: 1200);
    Future<void>.delayed(hold, () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        AppPageRoute<void>(
          builder: (_) => widget.side == AppSide.business
              ? const ProviderRootShell()
              : const RootShell(),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final String text = widget.side == AppSide.business
        ? 'Switching to your business'
        : 'Switching to booking';
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            PenLoader(size: 72, semanticsLabel: text),
            const SizedBox(height: 20),
            Text(
              text,
              style: AppTypography.titleSmall.copyWith(
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
