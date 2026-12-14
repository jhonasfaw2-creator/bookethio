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
  static const String _reg = 'PhosphorRegular';

  // ── Regular (small UI glyphs) ───────────────────────────────────────────
  static const IconData bell = IconData(0xe0ce, fontFamily: _reg);
  static const IconData caretDown = IconData(0xe136, fontFamily: _reg);
  static const IconData caretRight = IconData(0xe13a, fontFamily: _reg);
  static const IconData magnifyingGlass = IconData(0xe30c, fontFamily: _reg);
  static const IconData heart = IconData(0xe2a8, fontFamily: _reg);
  static const IconData clock = IconData(0xe19a, fontFamily: _reg);
  static const IconData calendarBlank = IconData(0xe10a, fontFamily: _reg);
  static const IconData warningCircle = IconData(0xe4e2, fontFamily: _reg);
  static const IconData caretLeft = IconData(0xe138, fontFamily: _reg);
  static const IconData plus = IconData(0xe3d4, fontFamily: _reg);
  static const IconData check = IconData(0xe182, fontFamily: _reg);
  static const IconData x = IconData(0xe4f6, fontFamily: _reg);
  static const IconData shareNetwork = IconData(0xe408, fontFamily: _reg);
  static const IconData star = IconData(0xe46a, fontFamily: _reg);

  // ── Fill ────────────────────────────────────────────────────────────────
  static const IconData mapPinFill = IconData(0xe316, fontFamily: _fill);
  static const IconData starFill = IconData(0xe46a, fontFamily: _fill);
  static const IconData checkCircleFill = IconData(0xe184, fontFamily: _fill);
  static const IconData heartFill = IconData(0xe2a8, fontFamily: _fill);
  static const IconData userFill = IconData(0xe4c2, fontFamily: _fill);
  static const IconData phoneFill = IconData(0xe3b8, fontFamily: _fill);
  static const IconData navigationArrowFill = IconData(
    0xeade,
    fontFamily: _fill,
  );
  static const IconData shareNetworkFill = IconData(0xe408, fontFamily: _fill);
  static const IconData lockSimpleFill = IconData(0xe308, fontFamily: _fill);
  static const IconData calendarPlusFill = IconData(0xe714, fontFamily: _fill);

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
  static const IconData sunFill = IconData(0xe472, fontFamily: _fill);
  static const IconData coinsFill = IconData(0xe78e, fontFamily: _fill);
  static const IconData bankFill = IconData(0xe0b4, fontFamily: _fill);
  static const IconData storefrontFill = IconData(0xe470, fontFamily: _fill);
  static const IconData arrowsLeftRight = IconData(0xe0a0, fontFamily: _reg);
  static const IconData listChecksFill = IconData(0xeadc, fontFamily: _fill);
  static const IconData clockFill = IconData(0xe19a, fontFamily: _fill);
  static const IconData walletFill = IconData(0xe68a, fontFamily: _fill);
  static const IconData imageFill = IconData(0xe2ca, fontFamily: _fill);
  static const IconData lightningFill = IconData(0xe2de, fontFamily: _fill);
  static const IconData chartBarFill = IconData(0xe150, fontFamily: _fill);
  static const IconData sealCheckFill = IconData(0xe606, fontFamily: _fill);
  static const IconData bellFill = IconData(0xe0ce, fontFamily: _fill);
  static const IconData translateFill = IconData(0xe4a2, fontFamily: _fill);
  static const IconData sparkleFill = IconData(0xe6a2, fontFamily: _fill);
  static const IconData shieldCheckFill = IconData(0xe40c, fontFamily: _fill);
  static const IconData fileTextFill = IconData(0xe23a, fontFamily: _fill);
  static const IconData envelopeSimpleFill = IconData(
    0xe218,
    fontFamily: _fill,
  );
  static const IconData calendarDotsFill = IconData(0xe7b4, fontFamily: _fill);
  static const IconData alarmFill = IconData(0xe006, fontFamily: _fill);
  static const IconData arrowsClockwiseFill = IconData(
    0xe094,
    fontFamily: _fill,
  );
  static const IconData calendarXFill = IconData(0xe10c, fontFamily: _fill);
  static const IconData gavelFill = IconData(0xea32, fontFamily: _fill);
  static const IconData gearSixFill = IconData(0xe272, fontFamily: _fill);
  static const IconData usersFill = IconData(0xe4d6, fontFamily: _fill);
  static const IconData gearFill = IconData(0xe270, fontFamily: _fill);
  static const IconData tagFill = IconData(0xe478, fontFamily: _fill);
  static const IconData receiptFill = IconData(0xe3ec, fontFamily: _fill);
  static const IconData eyeFill = IconData(0xe220, fontFamily: _fill);
  static const IconData copyFill = IconData(0xe1ca, fontFamily: _fill);
  static const IconData plusCircleFill = IconData(0xe3d6, fontFamily: _fill);
  static const IconData minusFill = IconData(0xe32a, fontFamily: _fill);
  static const IconData minusCircleFill = IconData(0xe32c, fontFamily: _fill);
  static const IconData dotsThreeFill = IconData(0xe1fe, fontFamily: _fill);
  static const IconData wifiSlashFill = IconData(0xe4f2, fontFamily: _fill);
  static const IconData cloudSlashFill = IconData(0xe1b6, fontFamily: _fill);
  static const IconData hourglassFill = IconData(0xe2b2, fontFamily: _fill);
  static const IconData arrowRightFill = IconData(0xe06c, fontFamily: _fill);
  static const IconData trayFill = IconData(0xe4aa, fontFamily: _fill);
  static const IconData broomFill = IconData(0xec54, fontFamily: _fill);
  static const IconData truckFill = IconData(0xe4b4, fontFamily: _fill);
  static const IconData giftFill = IconData(0xe276, fontFamily: _fill);
  static const IconData imageBrokenFill = IconData(0xe7a8, fontFamily: _fill);
  static const IconData questionFill = IconData(0xe3e8, fontFamily: _fill);
  static const IconData signOutFill = IconData(0xe42a, fontFamily: _fill);
  static const IconData trashFill = IconData(0xe4a6, fontFamily: _fill);
  static const IconData pencilSimpleFill = IconData(0xe3b4, fontFamily: _fill);
}
