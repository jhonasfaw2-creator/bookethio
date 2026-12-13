import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the bundled fonts' licences (Inter: SIL OFL 1.1; Phosphor: MIT) to
/// the app's licence page.
///
/// OFL 1.1 asks that the licence travel with the font
/// (openfontlicense.org, condition 2); Flutter's [LicenseRegistry] is how
/// bundled assets show up in `showLicensePage`.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    final String text = await rootBundle.loadString(
      'assets/fonts/Inter-OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(const <String>['Inter'], text);
  });
  LicenseRegistry.addLicense(() async* {
    final String text = await rootBundle.loadString(
      'assets/fonts/Phosphor-LICENSE.txt',
    );
    yield LicenseEntryWithLineBreaks(const <String>['Phosphor Icons'], text);
  });
  LicenseRegistry.addLicense(() async* {
    final String text = await rootBundle.loadString(
      'assets/fonts/Sora-OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(const <String>['Sora'], text);
  });
}
