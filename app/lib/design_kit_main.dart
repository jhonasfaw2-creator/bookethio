import 'package:flutter/material.dart';

import 'design_system/app_colors.dart';
import 'design_system/app_theme.dart';
import 'design_system/app_typography.dart';
import 'design_system/bota_fonts.dart';
import 'design_system/widgets/bota_button.dart';
import 'design_system/widgets/glass_icon.dart';
import 'design_system/widgets/glass_surface.dart';
import 'design_system/widgets/grouped_fields.dart';

/// BOTA design kit: every building block on one screen, for checking on a
/// real phone. Run with `flutter run -t lib/design_kit_main.dart`.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  runApp(const DesignKitApp());
}

class DesignKitApp extends StatelessWidget {
  const DesignKitApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'BOTA design kit',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    home: const DesignKitScreen(),
  );
}

class DesignKitScreen extends StatefulWidget {
  const DesignKitScreen({super.key});

  @override
  State<DesignKitScreen> createState() => _DesignKitScreenState();
}

class _DesignKitScreenState extends State<DesignKitScreen> {
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _name = TextEditingController();
  bool _loading = false;
  bool _lite = false;
  bool _on = true;
  String _area = 'Bole';
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _phone.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _phoneOk => _phone.text.replaceAll(' ', '').length >= 9;

  Future<void> _fakeSend() async {
    setState(() => _loading = true);
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (!mounted) return;
    setState(() => _loading = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Code sent to your phone')));
  }

  void _sheet() => showModalBottomSheet<void>(
    context: context,
    builder: (context) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Cancel this booking?', style: AppTypography.sectionTitle),
          const SizedBox(height: 8),
          Text(
            'You get ETB 120 back to telebirr within a day.',
            style: AppTypography.bodyLarge.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          BotaButton(
            label: 'Keep booking',
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(height: 10),
          BotaButton(
            label: 'Cancel booking',
            style: BotaButtonStyle.ghost,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final double bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      body: Stack(
        children: <Widget>[
          ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.paddingOf(context).top + 24,
              20,
              120 + bottom,
            ),
            children: <Widget>[
              Text('Good evening,\nSelam', style: AppTypography.hero),
              const SizedBox(height: 28),
              Text('Type', style: AppTypography.sectionTitle),
              const SizedBox(height: 12),
              Text('Bookings', style: AppTypography.screenTitle),
              Text('Next up', style: AppTypography.sectionTitle),
              Text('Fade & beard trim', style: AppTypography.titleSmall),
              Text(
                'Tomorrow at 10:30 with Dawit.',
                style: AppTypography.bodyLarge,
              ),
              Text(
                'Free to cancel until 9:30.',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: 32),

              Text('Sign in', style: AppTypography.sectionTitle),
              const SizedBox(height: 12),
              GroupedFields(
                fields: <GroupedField>[
                  GroupedField(
                    label: 'Phone number',
                    controller: _phone,
                    prefix: '+251',
                    hint: '9 11 23 45 67',
                    keyboardType: TextInputType.phone,
                    autofillHints: const <String>[
                      AutofillHints.telephoneNumberNational,
                    ],
                  ),
                  GroupedField(
                    label: 'Your name',
                    controller: _name,
                    hint: 'First name',
                    autofillHints: const <String>[AutofillHints.givenName],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              BotaButton(
                label: 'Send code',
                semanticsLabel: 'Sending code',
                loading: _loading,
                onPressed: _phoneOk ? _fakeSend : null,
              ),
              const SizedBox(height: 10),
              BotaButton(
                label: 'Ask before you cancel',
                style: BotaButtonStyle.ghost,
                onPressed: _sheet,
              ),
              const SizedBox(height: 6),
              Text(
                'Type 9 digits: the button wakes with a light sweep.',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: 32),

              Text('Area', style: AppTypography.sectionTitle),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <String>['Bole', 'Kazanchis', 'Piassa', 'CMC']
                    .map(
                      (a) => ChoiceChip(
                        label: Text(a),
                        selected: _area == a,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _area = a),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 20),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Taking bookings', style: AppTypography.titleSmall),
                value: _on,
                onChanged: (v) => setState(() => _on = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Lite glass (no blur)',
                  style: AppTypography.titleSmall,
                ),
                subtitle: Text(
                  'For phones that struggle with blur.',
                  style: AppTypography.bodySmall,
                ),
                value: _lite,
                onChanged: (v) => setState(() => _lite = v),
              ),
              const SizedBox(height: 24),

              Text('Categories', style: AppTypography.sectionTitle),
              const SizedBox(height: 14),
              Wrap(
                spacing: 14,
                runSpacing: 18,
                children: GlassKind.values
                    .map(
                      (k) => SizedBox(
                        width: 68,
                        child: Column(
                          children: <Widget>[
                            BotaGlassIcon(k, size: 56, lite: _lite),
                            const SizedBox(height: 6),
                            Text(
                              k.name[0].toUpperCase() + k.name.substring(1),
                              style: AppTypography.labelSmall.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),

          // Floating glass tab bar, like Home.
          Positioned(
            left: 20,
            right: 20,
            bottom: 18 + bottom,
            child: GlassSurface(
              lite: _lite,
              child: SizedBox(
                height: 62,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    _tabItem(0, GlassKind.home, 'Home'),
                    _tabItem(1, GlassKind.book, 'Bookings'),
                    _tabItem(2, GlassKind.all, 'Explore'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabItem(int i, GlassKind kind, String label) {
    final bool on = _tab == i;
    return Semantics(
      selected: on,
      button: true,
      label: label,
      child: GestureDetector(
        onTap: () => setState(() => _tab = i),
        behavior: HitTestBehavior.opaque,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: on ? 1 : 0.55,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: ColorFiltered(
              colorFilter: on
                  ? const ColorFilter.mode(Color(0x00000000), BlendMode.dst)
                  : const ColorFilter.matrix(<double>[
                      0.21, 0.72, 0.07, 0, 0, //
                      0.21, 0.72, 0.07, 0, 0, //
                      0.21, 0.72, 0.07, 0, 0, //
                      0, 0, 0, 1, 0, //
                    ]),
              child: BotaGlassIcon(kind, size: 34, lite: _lite),
            ),
          ),
        ),
      ),
    );
  }
}
