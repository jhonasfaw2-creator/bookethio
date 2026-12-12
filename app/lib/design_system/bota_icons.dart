import 'package:flutter/widgets.dart';

/// Phosphor "fill" glyphs used by BOTA (phosphoricons.com, MIT).
///
/// The font is bundled in assets/fonts; code points come from Phosphor's
/// own Flutter package (phosphor_flutter 2.1.0, `phosphor_icons_fill.dart`).
/// Keep these `const` so release builds can tree-shake the font.
@immutable
final class BotaIcons {
  const BotaIcons._();

  static const String _fill = 'PhosphorFill';

  static const IconData scissors = IconData(0xeae0, fontFamily: _fill);
  static const IconData hairDryer = IconData(0xea66, fontFamily: _fill);
  static const IconData flowerLotus = IconData(0xe6cc, fontFamily: _fill);
  static const IconData stethoscope = IconData(0xe7ea, fontFamily: _fill);
  static const IconData tooth = IconData(0xe9cc, fontFamily: _fill);
  static const IconData barbell = IconData(0xe0b6, fontFamily: _fill);
  static const IconData car = IconData(0xe112, fontFamily: _fill);
  static const IconData camera = IconData(0xe10e, fontFamily: _fill);
  static const IconData graduationCap = IconData(0xe62c, fontFamily: _fill);
  static const IconData squaresFour = IconData(0xe464, fontFamily: _fill);
  static const IconData house = IconData(0xe2c2, fontFamily: _fill);
  static const IconData calendarCheck = IconData(0xe712, fontFamily: _fill);
}
