import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// A copy put back after a reinstall must not claim that this install already
/// asked for notification permission: then it would never ask.
void main() {
  test('what a copy says about the phone is not put back', () async {
    final Env old = Env(now: DateTime.utc(2026, 6, 15, 9));
    final SettingsRepository was = SettingsRepository(old.db, old.ctx);
    await was.setString('notificationsAsked', 'true');
    await was.setString('userName', 'Sam');
    final String copy = await ExportService(old.db, old.ctx).exportJson();
    await old.close();

    final Env fresh = Env(now: DateTime.utc(2026, 6, 16, 9));
    addTearDown(fresh.close);
    final SettingsRepository now = SettingsRepository(fresh.db, fresh.ctx);
    await RestoreService(fresh.db).restore(copy);
    expect(await now.getString('userName'), 'Sam');
    expect(await now.getString('notificationsAsked'), isNot('true'));

    // And what this phone knew itself stays.
    await now.setString('notificationsAsked', 'true');
    await RestoreService(fresh.db)
        .restore(copy.replaceAll('notificationsAsked', 'somethingElse'));
    expect(await now.getString('notificationsAsked'), 'true');
  });
}
