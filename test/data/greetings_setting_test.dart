import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/ui/today/greetings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('playful greetings defaults on and goes through History', () async {
    final Env env = Env(now: DateTime.utc(2026, 1, 5, 9));
    addTearDown(env.close);

    expect(await env.settings.getBool(SettingKeys.playfulGreetings), isTrue);
    expect(settingLabels[SettingKeys.playfulGreetings], 'Playful greetings');

    await env.settings.setBool(SettingKeys.playfulGreetings, false);
    final List<ChangeEntry> history = await env.history.watchHistory().first;
    expect(history.first.summary, 'Playful greetings turned off');
  });

  test('playful greetings is exported and restored', () async {
    final Env source = Env(now: DateTime.utc(2026, 1, 5, 9));
    addTearDown(source.close);
    await source.settings.setBool(SettingKeys.playfulGreetings, false);
    final String copy = await source.export.exportJson();

    final Env fresh = Env(now: DateTime.utc(2026, 1, 6, 9));
    addTearDown(fresh.close);
    expect(await fresh.settings.getBool(SettingKeys.playfulGreetings), isTrue);
    await RestoreService(fresh.db).restore(copy);
    expect(await fresh.settings.getBool(SettingKeys.playfulGreetings), isFalse);
  });

  test('the greeting memory stays out of History and Undo', () async {
    final Env env = Env(now: DateTime.utc(2026, 1, 5, 9));
    addTearDown(env.close);

    await saveGreetingState(
      env.db,
      '{"active":"morning","pools":{"morning":{"order":[2,0,1],"at":1}}}',
    );
    expect(
      await env.settings.getString(SettingKeys.greetingState),
      contains('"active":"morning"'),
    );
    expect(await env.db.select(env.db.changeLogs).get(), isEmpty);
    expect(await env.history.watchHistory().first, isEmpty);
    expect(await env.history.undoLatest(), isNull);
    expect(phoneOnlySettings, contains(SettingKeys.greetingState));
  });

  test('restoring a copy does not replace the greeting memory', () async {
    final Env source = Env(now: DateTime.utc(2026, 1, 5, 9));
    addTearDown(source.close);
    await saveGreetingState(source.db, '{"active":"done","pools":{}}');
    final String copy = await source.export.exportJson();

    final Env fresh = Env(now: DateTime.utc(2026, 1, 6, 9));
    addTearDown(fresh.close);
    await saveGreetingState(fresh.db, '{"active":"empty","pools":{}}');
    await RestoreService(fresh.db).restore(copy);
    expect(
      await fresh.settings.getString(SettingKeys.greetingState),
      contains('"active":"empty"'),
    );
  });

  test(
    'the export still carries the hidden key until export filters it',
    () async {
      final Env env = Env(now: DateTime.utc(2026, 1, 5, 9));
      addTearDown(env.close);
      await saveGreetingState(env.db, '{"active":"morning","pools":{}}');
      final Map<String, dynamic> doc =
          jsonDecode(await env.export.exportJson()) as Map<String, dynamic>;
      final List<dynamic> settings =
          (doc['data'] as Map<String, dynamic>)['settings'] as List<dynamic>;
      expect(
        settings.any(
          (dynamic s) =>
              (s as Map<String, dynamic>)['key'] == SettingKeys.greetingState,
        ),
        isTrue,
        reason: 'ExportService does not filter phoneOnlySettings yet',
      );
    },
  );
}
