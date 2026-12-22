/// Setting keys the Welcome flow writes that `lib/data/settings_keys.dart`
/// does not define yet. Listed in the package report so they can be promoted
/// into [SettingKeys] once the Settings package agrees on them.
library;

import 'package:aurora/data/settings_keys.dart';

/// Welcome-only setting keys.
abstract final class WelcomeKeys {
  /// What the user asked Aurora to call them, stored as a string.
  ///
  /// The Settings root screen's "What I call you" field should read and write
  /// the same key so the name survives the first run.
  static const String userName = SettingKeys.userName;
}
