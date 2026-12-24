/// When Aurora reads its answers aloud.
///
/// Stored in `readAloudWhen`. The old `readAloud` switch is only read when
/// `readAloudWhen` has never been set, so older phones and backups keep
/// reading aloud if they had it on.
library;

import 'aurora_database.dart';
import 'settings_keys.dart';

enum ReadAloudWhen { always, spoken, never }

/// The stored value for [mode]: `always`, `spoken` or `never`.
String readAloudWhenId(ReadAloudWhen mode) => mode.name;

/// Read aloud mode for a settings snapshot. A missing row falls back to the
/// old switch; an unknown value counts as `spoken`.
ReadAloudWhen readAloudWhenOf(Map<String, Setting> all) {
  final Setting? row = all[SettingKeys.readAloudWhen];
  if (row == null) {
    final Setting? old = all[SettingKeys.readAloud];
    return old != null && old.value == 'true'
        ? ReadAloudWhen.always
        : ReadAloudWhen.spoken;
  }
  return switch (row.value) {
    'always' => ReadAloudWhen.always,
    'never' => ReadAloudWhen.never,
    _ => ReadAloudWhen.spoken,
  };
}
