import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/grouped_fields.dart';

// The sign-in screens (phone, code, name), redrawn for the BOTA redesign:
// white page, a round back button, one big title, fields in the grouped
// outline used across the app, and one violet pill at the bottom. Choices
// and focus are ink; violet is kept for the main button (FOUNDATIONS).

/// White page with a round back button, scrolling content and a button
/// that stays above the keyboard.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.child,
    this.showBack = false,
    this.onBack,
    this.footer,
  });

  final Widget child;
  final bool showBack;
  final VoidCallback? onBack;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: 56,
              child: showBack
                  ? Padding(
                      padding: const EdgeInsets.only(left: 12, top: 6),
                      child: AuthBackButton(
                        onPressed: onBack ?? () => Navigator.maybePop(context),
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                child: child,
              ),
            ),
            if (footer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: footer,
              ),
          ],
        ),
      ),
    );
  }
}

/// A 44 px round button with a caret, on a light grey disc.
class AuthBackButton extends StatelessWidget {
  const AuthBackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Back',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.surfaceAlt,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            BotaIcons.caretLeft,
            size: 20,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// The page's one big title and a line under it.
class AuthTitle extends StatelessWidget {
  const AuthTitle({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(title, style: AppTypography.screenTitle),
        ),
        const SizedBox(height: 10),
        Text(
          subtitle,
          style: AppTypography.bodyLarge.copyWith(
            color: AppColors.textSecondary,
            height: 22 / 16,
          ),
        ),
      ],
    );
  }
}

/// The violet pill: the one main action on a sign-in screen.
class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) =>
      BotaButton(label: label, onPressed: onPressed, loading: loading);
}

/// The white pill with an ink outline: a second choice.
class AuthSecondaryButton extends StatelessWidget {
  const AuthSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => BotaButton(
    label: label,
    onPressed: onPressed,
    style: BotaButtonStyle.ghost,
  );
}

enum AuthBannerKind { error, warning, success, info }

/// A short message under a field: red for errors, grey for waiting, violet
/// for good news. Plain words only.
class AuthBanner extends StatelessWidget {
  const AuthBanner({
    super.key,
    required this.message,
    this.kind = AuthBannerKind.error,
  });

  final String message;
  final AuthBannerKind kind;

  ({Color bg, Color fg, IconData icon}) get _style => switch (kind) {
    AuthBannerKind.error => (
      bg: AppColors.errorSoft,
      fg: AppColors.onErrorSoft,
      icon: BotaIcons.warningCircle,
    ),
    AuthBannerKind.warning => (
      bg: AppColors.warningSoft,
      fg: AppColors.onWarningSoft,
      icon: BotaIcons.clock,
    ),
    AuthBannerKind.success => (
      bg: AppColors.successSoft,
      fg: AppColors.onSuccessSoft,
      icon: BotaIcons.check,
    ),
    AuthBannerKind.info => (
      bg: AppColors.infoSoft,
      fg: AppColors.onInfoSoft,
      icon: BotaIcons.warningCircle,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final ({Color bg, Color fg, IconData icon}) s = _style;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: s.bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(s.icon, color: s.fg, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: AppTypography.bodyMedium.copyWith(
                  color: s.fg,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The phone number in the grouped outline, with "+251" fixed in front:
/// 9 digits, starting with 9 or 7, typed as "911 234 567".
class EthiopianPhoneField extends StatefulWidget {
  const EthiopianPhoneField({
    super.key,
    required this.controller,
    this.errorText,
    this.onChanged,
    this.enabled = true,
    this.onSubmitted,
  });

  /// Holds the 9 digits only (no spaces), whatever is shown.
  final TextEditingController controller;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;

  @override
  State<EthiopianPhoneField> createState() => _EthiopianPhoneFieldState();
}

class _EthiopianPhoneFieldState extends State<EthiopianPhoneField> {
  late final TextEditingController _shown = TextEditingController(
    text: groupPhoneDigits(widget.controller.text),
  );

  @override
  void initState() {
    super.initState();
    _shown.addListener(_sync);
  }

  void _sync() {
    final String digits = _shown.text.replaceAll(' ', '');
    if (digits == widget.controller.text) return;
    widget.controller.text = digits;
    widget.onChanged?.call(digits);
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !widget.enabled,
      child: GroupedFields(
        errorText: widget.errorText,
        fields: <GroupedField>[
          GroupedField(
            label: 'Phone number',
            controller: _shown,
            prefix: '+251',
            hint: '911 234 567',
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[
              AutofillHints.telephoneNumberNational,
            ],
            inputFormatters: <TextInputFormatter>[PhoneGroupingFormatter()],
            onSubmitted: widget.onSubmitted,
          ),
        ],
      ),
    );
  }
}

/// "911234567" → "911 234 567".
String groupPhoneDigits(String digits) {
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i == 3 || i == 6) out.write(' ');
    out.write(digits[i]);
  }
  return out.toString();
}

/// Keeps digits only, at most 9 (a leading 0 or 251 pasted in is dropped),
/// and shows them in groups of three.
class PhoneGroupingFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    String digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('251') && digits.length > 9) {
      digits = digits.substring(3);
    }
    if (digits.startsWith('0') && digits.length > 9) {
      digits = digits.substring(1);
    }
    if (digits.length > 9) digits = digits.substring(0, 9);
    final String text = groupPhoneDigits(digits);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// The code: one field (so pasting and SMS autofill work) shown as six
/// boxes. The box being typed is outlined in ink; a wrong code outlines them
/// in red and gives a short shake.
class OtpInput extends StatefulWidget {
  const OtpInput({
    super.key,
    this.length = 6,
    required this.onCompleted,
    this.onChanged,
    this.hasError = false,
    this.enabled = true,
    this.autofocus = true,
    this.controller,
  });

  final int length;

  /// Lets the screen put in a code read from the SMS.
  final TextEditingController? controller;
  final ValueChanged<String> onCompleted;
  final ValueChanged<String>? onChanged;
  final bool hasError;
  final bool enabled;
  final bool autofocus;

  @override
  State<OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<OtpInput>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _ctrl =
      widget.controller ?? TextEditingController();
  final FocusNode _focus = FocusNode();
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    // A code put in from outside (the SMS) redraws the boxes.
    _ctrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(OtpInput old) {
    super.didUpdateWidget(old);
    if (widget.hasError && !old.hasError) {
      if (!AppMotion.reduceMotionOf(context)) _shake.forward(from: 0);
      HapticFeedback.mediumImpact();
      // A wrong code is cleared so the next try starts from the first box.
      _ctrl.clear();
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    if (widget.controller == null) _ctrl.dispose();
    _focus.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _changed(String code) {
    setState(() {});
    widget.onChanged?.call(code);
    if (code.length == widget.length) widget.onCompleted(code);
  }

  @override
  Widget build(BuildContext context) {
    final String code = _ctrl.text;
    return Semantics(
      label: 'Code, ${widget.length} digits',
      value: code.split('').join(' '),
      textField: true,
      child: AnimatedBuilder(
        animation: _shake,
        builder: (BuildContext context, Widget? child) => Transform.translate(
          // Three quick swings that die away.
          offset: Offset(
            10 * math.sin(_shake.value * math.pi * 6) * (1 - _shake.value),
            0,
          ),
          child: child,
        ),
        child: Stack(
          children: <Widget>[
            // The real field, invisible, under the boxes.
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  enabled: widget.enabled,
                  autofocus: widget.autofocus,
                  keyboardType: TextInputType.number,
                  autofillHints: const <String>[AutofillHints.oneTimeCode],
                  showCursor: false,
                  enableInteractiveSelection: false,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(widget.length),
                  ],
                  onChanged: _changed,
                ),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _focus.requestFocus();
                SystemChannels.textInput.invokeMethod<void>('TextInput.show');
              },
              child: ExcludeSemantics(
                child: Row(
                  children: <Widget>[
                    for (int i = 0; i < widget.length; i++) ...<Widget>[
                      if (i > 0)
                        SizedBox(width: i == widget.length ~/ 2 ? 14 : 8),
                      Expanded(
                        child: _Box(
                          digit: i < code.length ? code[i] : null,
                          active:
                              _focus.hasFocus &&
                              (i == code.length ||
                                  (i == widget.length - 1 &&
                                      code.length == widget.length)),
                          error: widget.hasError,
                        ),
                      ),
                    ],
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

class _Box extends StatelessWidget {
  const _Box({required this.digit, required this.active, required this.error});

  final String? digit;
  final bool active;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final Color edge = error
        ? AppColors.error
        : active
        ? AppColors.textPrimary
        : digit != null
        ? AppColors.borderStrong
        : AppColors.border;
    return AnimatedContainer(
      duration: AppMotion.durationOf(context, AppMotion.fast),
      height: 60,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: digit == null && !active
            ? AppColors.surfaceAlt
            : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: edge, width: active || error ? 2 : 1),
      ),
      child: digit != null
          ? Text(
              digit!,
              style: AppTypography.sectionTitle.copyWith(
                fontSize: 24,
                height: 1,
              ),
            )
          : active
          ? const _Caret()
          : null,
    );
  }
}

/// A blinking text cursor in the empty active box.
class _Caret extends StatefulWidget {
  const _Caret();

  @override
  State<_Caret> createState() => _CaretState();
}

class _CaretState extends State<_Caret> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduceMotionOf(context)) {
      _c
        ..stop()
        ..value = 0;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (BuildContext context, _) => Opacity(
      opacity: _c.value < 0.5 ? 1 : 0,
      child: Container(width: 2, height: 26, color: AppColors.textPrimary),
    ),
  );
}
