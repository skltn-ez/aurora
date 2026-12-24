import 'dart:convert';
import 'dart:typed_data';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/shell/ports/data_port.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/ui/settings/keys_pane.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';

import '../agent/remote/support.dart';
import 'support.dart';

/// A secure store whose delete always fails.
final class _StubbornSecrets implements SecretStore {
  final MemorySecretStore _inner = MemorySecretStore();

  @override
  Future<String?> read(String key) => _inner.read(key);

  @override
  Future<void> write(String key, String value) => _inner.write(key, value);

  @override
  Future<void> delete(String key) async {
    throw StateError('the keychain refused');
  }
}

/// A data port that records whether its own delete ran.
final class _InnerData implements DataPort {
  _InnerData({this.result = true});

  final bool result;
  int deleteCalls = 0;
  String? picked;
  final RestorePreview preview = const RestorePreview(
    exportedAtUtc: null,
    tasks: 1,
    habits: 2,
    meals: 3,
    transactions: 4,
  );
  final List<String> putBacks = <String>[];

  @override
  bool get isAvailable => true;

  @override
  Future<ExportOutcome> exportFile() async => ExportOutcome.saved;

  @override
  Future<String?> pickCopy() async => picked;

  @override
  RestorePreview previewCopy(String json) => preview;

  @override
  Future<void> putBack(String json) async => putBacks.add(json);

  @override
  Future<bool> deleteEverything() async {
    deleteCalls++;
    return result;
  }
}

Future<String> _saveHome(OwnServiceStore store) async {
  final OwnSaveResult result = await store.save(
    url: 'http://192.168.1.20:8080/v1',
    key: 'own-key-0123456789abcdef',
    name: 'Kitchen',
    hear: 'whisper-1',
  );
  return (result as OwnSaveSuccess).service.id;
}

void main() {
  test('a saved own id is the preferred agent with its id', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    final SettingsRepository settings = SettingsRepository(data.db, data.ctx);
    final OwnServiceStore store = OwnServiceStore(MemorySecretStore());
    final String id = await _saveHome(store);

    await settings.setString(kPreferredAgentSetting, id);
    final RemoteOptions o = await remoteOptionsFrom(
      settings,
      ownServices: store,
    );

    expect(o.builtIn, isFalse);
    expect(o.preferred, AiService.own);
    expect(o.ownServiceId, id);
  });

  test('an own id that no longer exists behaves like Built in', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    final SettingsRepository settings = SettingsRepository(data.db, data.ctx);
    final OwnServiceStore store = OwnServiceStore(MemorySecretStore());

    await settings.setString(kPreferredAgentSetting, 'own_gone0000001');
    final RemoteOptions o = await remoteOptionsFrom(
      settings,
      ownServices: store,
    );

    expect(o.builtIn, isTrue);
    expect(o.preferred, isNull);
    expect(o.ownServiceId, isNull);
  });

  test('an own id with no store to check it against is Built in', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    final SettingsRepository settings = SettingsRepository(data.db, data.ctx);

    await settings.setString(kPreferredAgentSetting, 'own_anything1');
    final RemoteOptions o = await remoteOptionsFrom(settings);

    expect(o.builtIn, isTrue);
    expect(o.ownServiceId, isNull);
  });

  test('Delete everything also clears the saved own services', () async {
    final MemorySecretStore secrets = MemorySecretStore();
    final OwnServiceStore store = OwnServiceStore(secrets);
    await _saveHome(store);
    expect(await store.loadAll(), hasLength(1));
    final _InnerData inner = _InnerData();
    final OwnServicesDataPort port = OwnServicesDataPort(
      inner: inner,
      ownServices: store,
    );

    expect(await port.deleteEverything(), isTrue);

    expect(await store.loadAll(), isEmpty);
    expect(await store.list(), isEmpty);
    expect(secrets.data.containsKey(OwnServiceStore.storageKey), isFalse);
    expect(inner.deleteCalls, 1);
  });

  test('a failed clear still runs the rest and reports failure', () async {
    final OwnServiceStore store = OwnServiceStore(_StubbornSecrets());
    await _saveHome(store);
    final _InnerData inner = _InnerData();
    final OwnServicesDataPort port = OwnServicesDataPort(
      inner: inner,
      ownServices: store,
    );

    expect(await port.deleteEverything(), isFalse);
    expect(inner.deleteCalls, 1);
  });

  test('an inner delete that fails is reported as a failure', () async {
    final OwnServiceStore store = OwnServiceStore(MemorySecretStore());
    final OwnServicesDataPort port = OwnServicesDataPort(
      inner: _InnerData(result: false),
      ownServices: store,
    );

    expect(await port.deleteEverything(), isFalse);
  });

  test('export and availability pass through to the inner port', () async {
    final _InnerData inner = _InnerData()..picked = '{"app":"aurora"}';
    final OwnServicesDataPort port = OwnServicesDataPort(
      inner: inner,
      ownServices: OwnServiceStore(MemorySecretStore()),
    );

    expect(port.isAvailable, isTrue);
    expect(await port.exportFile(), ExportOutcome.saved);
    expect(await port.pickCopy(), '{"app":"aurora"}');
    expect(port.previewCopy('{"copy":1}'), same(inner.preview));
    await port.putBack('{"copy":1}');
    expect(inner.putBacks, <String>['{"copy":1}']);
  });

  test('putBack cancels alarms only after a successful restore', () async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    await data.tasks.createTask(
      title: 'Dentist on Thursday',
      day: '2025-12-22',
    );
    final String copy = await data.export.exportJson();
    await data.tasks.createTask(
      title: 'Written after the copy',
      day: '2025-12-23',
    );

    final MemoryKeys keys = MemoryKeys()..saved['claude'] = 'k3y4';
    final List<String> events = <String>[];
    final List<String> titlesAtCancel = <String>[];
    String picked = copy;
    final AuroraDataPort port = AuroraDataPort(
      db: data.db,
      ctx: data.ctx,
      keys: keys,
      cancelAlarms: () async {
        events.add('cancel');
        titlesAtCancel.addAll(
          (await data.db.select(data.db.tasks).get()).map((Task t) => t.title),
        );
      },
      afterRestore: () async {
        events.add('after');
      },
      pickFile: () async => XFile.fromData(
        Uint8List.fromList(utf8.encode(picked)),
        name: 'aurora-copy.json',
      ),
    );

    final String? pickedCopy = await port.pickCopy();
    expect(pickedCopy, copy);
    await port.putBack(pickedCopy!);

    expect(events, <String>['cancel', 'after']);
    expect(titlesAtCancel, contains('Dentist on Thursday'));
    expect(titlesAtCancel, isNot(contains('Written after the copy')));
    expect(keys.saved, <String, String>{'claude': 'k3y4'});

    picked = '{"app":"not aurora"}';
    final String? badCopy = await port.pickCopy();
    await expectLater(
      port.putBack(badCopy!),
      throwsA(
        isA<RestoreException>().having(
          (RestoreException e) => e.problem,
          'problem',
          RestoreProblem.notAurora,
        ),
      ),
    );
    expect(events, <String>['cancel', 'after']);
  });
}
