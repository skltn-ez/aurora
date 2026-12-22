import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

/// Font families registered in `pubspec.yaml`.
abstract final class AuroraFonts {
  /// Albert Sans, a variable-weight sans serif.
  static const String sans = 'Albert Sans';

  /// Yellowtail, the script face used for page titles.
  static const String script = 'Yellowtail';
}

/// Builds an Albert Sans style with both [fontWeight] and the variable
/// `wght` axis, so the bundled variable font picks the right weight on every
/// platform.
TextStyle auroraSans({
  required double fontSize,
  FontWeight fontWeight = FontWeight.w400,
  double? height,
  double? letterSpacing,
  Color? color,
  TextDecoration? decoration,
  FontStyle? fontStyle,
}) {
  return TextStyle(
    fontFamily: AuroraFonts.sans,
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontVariations: <FontVariation>[
      FontVariation('wght', fontWeight.value.toDouble()),
    ],
    height: height,
    letterSpacing: letterSpacing,
    color: color,
    decoration: decoration,
    fontStyle: fontStyle,
  );
}

/// Builds a Yellowtail script style.
TextStyle auroraScript({
  required double fontSize,
  double? height,
  Color? color,
}) {
  return TextStyle(
    fontFamily: AuroraFonts.script,
    fontSize: fontSize,
    fontWeight: FontWeight.w400,
    height: height,
    color: color,
  );
}

bool _fontLicensesRegistered = false;

/// Adds the bundled font licences to Flutter's [LicenseRegistry].
///
/// Calling this more than once is harmless.
void registerAuroraFontLicenses() {
  if (_fontLicensesRegistered) {
    return;
  }
  _fontLicensesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    final String sans = await rootBundle.loadString(
      'assets/fonts/AlbertSans-OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(<String>['Albert Sans'], sans);

    final String script = await rootBundle.loadString(
      'assets/fonts/Yellowtail-LICENSE.txt',
    );
    yield LicenseEntryWithLineBreaks(<String>['Yellowtail'], script);
  });
}
