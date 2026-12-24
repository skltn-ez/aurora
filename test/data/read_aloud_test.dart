import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('read aloud defaults to when I speak, own voice off', () async {
    final Env env = Env();
    addTearDown(env.close);
    expect(await env.settings.getString(SettingKeys.readAloudWhen), 'spoken');
    expect(await env.settings.getBool(SettingKeys.readAloudOwnVoice), isFalse);
  });

  test('the mode helper reads the old switch and ignores unknown values', () {
    Map<String, Setting> rows(String key, String value) => <String, Setting>{
      key: Setting(key: key, type: 'string', value: value),
    };

    expect(
      readAloudWhenOf(<String, Setting>{
        SettingKeys.readAloud: const Setting(
          key: SettingKeys.readAloud,
          type: 'bool',
          value: 'true',
        ),
      }),
      ReadAloudWhen.always,
    );
    expect(
      readAloudWhenOf(rows(SettingKeys.readAloudWhen, 'never')),
      ReadAloudWhen.never,
    );
    expect(
      readAloudWhenOf(rows(SettingKeys.readAloudWhen, 'always')),
      ReadAloudWhen.always,
    );
    expect(
      readAloudWhenOf(rows(SettingKeys.readAloudWhen, 'weird')),
      ReadAloudWhen.spoken,
    );
    expect(readAloudWhenOf(const <String, Setting>{}), ReadAloudWhen.spoken);
  });

  test('an upgraded phone with the old switch on becomes Always', () async {
    final Env env = Env();
    addTearDown(env.close);
    await env.db.customStatement(
      "DELETE FROM settings WHERE key = '${SettingKeys.readAloudWhen}'",
    );
    await env.settings.setBool(SettingKeys.readAloud, true);

    await env.db.ensureDefaults();

    expect(await env.settings.getString(SettingKeys.readAloudWhen), 'always');
  });

  test(
    'an upgraded phone with the old switch off stays When I speak',
    () async {
      final Env env = Env();
      addTearDown(env.close);
      await env.db.customStatement(
        "DELETE FROM settings WHERE key = '${SettingKeys.readAloudWhen}'",
      );
      await env.settings.setBool(SettingKeys.readAloud, false);

      await env.db.ensureDefaults();

      expect(await env.settings.getString(SettingKeys.readAloudWhen), 'spoken');
    },
  );

  test('changing read aloud lands in History with the chosen words', () async {
    final Env env = Env();
    addTearDown(env.close);

    await env.settings.setString(SettingKeys.readAloudWhen, 'always');
    await env.settings.setBool(SettingKeys.readAloudOwnVoice, true);

    final List<ChangeLog> log = await env.db.select(env.db.changeLogs).get();
    expect(
      log.map((ChangeLog row) => row.summary),
      contains('Read answers aloud changed to Always'),
    );
    expect(
      log.map((ChangeLog row) => row.summary),
      contains('My own voice for reading aloud turned on'),
    );
  });

  test('export carries both read aloud settings', () async {
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString(SettingKeys.readAloudWhen, 'never');
    await env.settings.setBool(SettingKeys.readAloudOwnVoice, true);

    final Map<String, Object?> doc =
        jsonDecode(await env.export.exportJson()) as Map<String, Object?>;
    final List<Object?> settings =
        ((doc['data'] as Map<String, Object?>)['settings'] as List<Object?>);
    final Map<String, String> values = <String, String>{
      for (final Object? raw in settings)
        ((raw as Map<String, Object?>)['key'] as String):
            (raw['value'] as String),
    };
    expect(values[SettingKeys.readAloudWhen], 'never');
    expect(values[SettingKeys.readAloudOwnVoice], 'true');
  });

  test('an old backup with read aloud on restores as Always', () async {
    final Env source = Env();
    addTearDown(source.close);
    await source.settings.setBool(SettingKeys.readAloud, true);

    // Shape the copy like one written before readAloudWhen existed.
    final Map<String, Object?> doc =
        jsonDecode(await source.export.exportJson()) as Map<String, Object?>;
    final Map<String, Object?> data = doc['data'] as Map<String, Object?>;
    final List<Map<String, Object?>> settings = <Map<String, Object?>>[
      for (final Object? raw in data['settings'] as List<Object?>)
        if ((raw as Map<String, Object?>)['key'] != SettingKeys.readAloudWhen)
          Map<String, Object?>.from(raw),
    ];
    data['settings'] = settings;
    for (final Map<String, Object?> row in settings) {
      if (row['key'] == SettingKeys.readAloud) row['value'] = 'true';
    }

    final Env target = Env();
    addTearDown(target.close);
    await RestoreService(target.db).restore(jsonEncode(doc));

    expect(
      await target.settings.getString(SettingKeys.readAloudWhen),
      'always',
    );
  });

  test('a backup with readAloudWhen keeps its chosen value', () async {
    final Env source = Env();
    addTearDown(source.close);
    await source.settings.setString(SettingKeys.readAloudWhen, 'never');

    final Env target = Env();
    addTearDown(target.close);
    await RestoreService(target.db).restore(await source.export.exportJson());

    expect(await target.settings.getString(SettingKeys.readAloudWhen), 'never');
  });
}
