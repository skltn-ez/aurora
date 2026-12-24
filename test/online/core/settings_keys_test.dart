// Every setting key is either shared through Aurora online or listed as
// belonging to one device. Adding a key without deciding fails here.
import 'dart:io';

import 'package:aurora/data/settings_keys.dart' show phoneOnlySettings;
import 'package:aurora/online/core/rows.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every setting key is shared or device only', () {
    final source = File('lib/data/settings_keys.dart').readAsStringSync();
    final pattern = RegExp(r"static const (\w+) = '([^']+)';");
    final keys = <String>[
      for (final match in pattern.allMatches(source)) match.group(2)!,
    ];
    expect(keys.length, greaterThan(20));

    final missing = <String>[
      for (final key in keys)
        if (!sharedSettingKeys.contains(key) && !isDeviceOnlySetting(key)) key,
    ];
    expect(missing, isEmpty, reason: 'not listed as shared or device only');

    // The two lists must not overlap, and neither may name an unknown key
    // that is not an online.* runtime setting.
    expect(sharedSettingKeys.intersection(deviceOnlySettingKeys), isEmpty);
    final known = keys.toSet();
    final unknownShared = sharedSettingKeys.difference(known);
    expect(unknownShared, isEmpty);
    final unknownDevice = deviceOnlySettingKeys
        .where(
          (key) =>
              !key.startsWith('online') && !phoneOnlySettings.contains(key),
        )
        .toSet()
        .difference(known);
    expect(unknownDevice, isEmpty);

    // Everything starting with online stays on the device.
    expect(isDeviceOnlySetting('online.clockOffset'), isTrue);
    expect(isDeviceOnlySetting('online.cursor'), isTrue);
    expect(isDeviceOnlySetting('theme'), isFalse);
  });

  test('a device-only setting is not read from an online row', () {
    expect(isDeviceOnlyMark('settings', '["timeZone"]'), isTrue);
    expect(isDeviceOnlyMark('settings', '["online.cursor"]'), isTrue);
    expect(isDeviceOnlyMark('settings', '["currency"]'), isFalse);
    expect(isDeviceOnlyMark('tasks', '["t1"]'), isFalse);
  });
}
