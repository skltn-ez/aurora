import 'dart:convert';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const String _otherKey = 'OTHERKEY-0123456789abcdef';

void main() {
  group('loading', () {
    test('missing and broken values count as empty', () async {
      final MemorySecretStore secrets = MemorySecretStore();
      final OwnServiceStore store = OwnServiceStore(secrets);
      expect(await store.loadAll(), isEmpty);
      expect(await store.list(), isEmpty);

      for (final String raw in <String>[
        '',
        '   ',
        '{not json',
        '42',
        '{"services": "no"}',
        '{"v":1,"services":[{"id":"bad","url":"https://api.example.com"}]}',
      ]) {
        secrets.data[OwnServiceStore.storageKey] = raw;
        expect(await store.loadAll(), isEmpty, reason: raw);
      }

      final OwnSaveResult saved = await store.save(
        url: 'https://api.example.com/v1',
        key: kFakeKey,
      );
      expect(saved, isA<OwnSaveSuccess>());
      expect((await store.loadAll()).single.url, 'https://api.example.com/v1');
    });

    test(
      'bad entries, duplicate ids and duplicate addresses are skipped',
      () async {
        final MemorySecretStore secrets = MemorySecretStore();
        secrets.data[OwnServiceStore.storageKey] = jsonEncode(<String, Object?>{
          'v': 1,
          'services': <Object?>[
            <String, Object?>{
              'id': 'own_one',
              'url': 'https://api.example.com/v1',
              'key': kFakeKey,
              'name': 'One',
            },
            <String, Object?>{
              'id': 'own_one',
              'url': 'https://other.example.com/v1',
              'key': _otherKey,
            },
            <String, Object?>{
              'id': 'own_two',
              'url': 'https://api.example.com/v1',
              'key': _otherKey,
            },
            <String, Object?>{
              'id': 'own_three',
              'url': 'http://api.example.com/v1',
            },
            <String, Object?>{
              'id': 'nope',
              'url': 'https://third.example.com/v1',
            },
            'not map',
          ],
        });
        final OwnServiceStore store = OwnServiceStore(secrets);
        final List<OwnService> all = await store.loadAll();
        expect(all.map((OwnService s) => s.id), <String>['own_one']);
        expect(all.single.name, 'One');
      },
    );
  });

  group('save', () {
    test('several services are saved and views hide secrets', () async {
      final MemorySecretStore secrets = MemorySecretStore();
      final OwnServiceStore store = OwnServiceStore(secrets);
      final OwnSaveSuccess first = await store.save(
        url: 'https://api.example.com/v1',
        key: kFakeKey,
        name: 'First',
        found: const <OwnModel>[OwnModel(id: 'm1', kind: OwnModelKind.answers)],
        updateAi: true,
        ai: 'm1',
        updateVoice: true,
        hear: 'h',
        say: 's',
        sound: 'alloy',
      ) as OwnSaveSuccess;
      expect(first.service.name, 'First');
      expect(first.service.hasKey, isTrue);
      expect(first.service.keyLast4, kFakeKey.substring(kFakeKey.length - 4));
      expect(first.service.ai, 'm1');
      expect(first.service.found.single.id, 'm1');
      expect(first.toString(), isNot(contains(kFakeKey)));
      expect(first.service.toString(), isNot(contains(kFakeKey)));
      expect(first.service.toString(), isNot(contains('api.example.com')));

      final OwnSaveSuccess second = await store.save(
        url: 'https://second.example.com/v1',
        key: _otherKey,
      ) as OwnSaveSuccess;
      expect(second.service.hasKey, isTrue);
      final List<OwnService> all = await store.loadAll();
      expect(all, hasLength(2));
      expect(all.first.key, kFakeKey);
      expect(all.first.toString(), isNot(contains(kFakeKey)));
      expect(all.first.toString(), isNot(contains('api.example.com')));
      expect(await store.list(), hasLength(2));
    });

    test(
      'saving the same address updates the entry and keeps its key',
      () async {
        final MemorySecretStore secrets = MemorySecretStore();
        final OwnServiceStore store = OwnServiceStore(secrets);
        final OwnSaveSuccess first = await store.save(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          name: 'Old',
        ) as OwnSaveSuccess;
        final String id = first.service.id;

        final OwnSaveSuccess updated = await store.save(
          url: 'https://api.example.com/v1/chat/completions/',
          name: 'New',
        ) as OwnSaveSuccess;
        expect(updated.service.id, id);
        expect(updated.service.name, 'New');
        expect(updated.service.hasKey, isTrue);
        expect(updated.service.url, 'https://api.example.com/v1');
        expect((await store.loadAll()).single.key, kFakeKey);

        final OwnSaveSuccess withModel = await store.save(
          url: 'https://api.example.com/v1',
          updateAi: true,
          ai: 'model-x',
        ) as OwnSaveSuccess;
        expect(withModel.service.ai, 'model-x');
        final OwnSaveSuccess renamed = await store.save(
          url: 'https://api.example.com/v1',
          name: 'Again',
        ) as OwnSaveSuccess;
        expect(renamed.service.ai, 'model-x');
        expect(renamed.service.id, id);

        final OwnSaveSuccess cleared = await store.save(
          url: 'https://api.example.com/v1',
          clearKey: true,
        ) as OwnSaveSuccess;
        expect(cleared.service.hasKey, isFalse);
        expect((await store.loadAll()).single.key, '');
        expect(await store.loadAll(), hasLength(1));
      },
    );

    test('bad address and public http are typed save failures', () async {
      final OwnServiceStore store = OwnServiceStore(MemorySecretStore());
      final OwnSaveFailure bad =
          await store.save(url: 'not a url') as OwnSaveFailure;
      expect(bad.status, OwnTestStatus.badAddress);
      final OwnSaveFailure plain =
          await store.save(url: 'http://api.example.com/v1') as OwnSaveFailure;
      expect(plain.status, OwnTestStatus.notHttps);
      expect(plain.toString(), isNot(contains('api.example.com')));
      expect(await store.loadAll(), isEmpty);
    });

    test(
      'changed scheme, host or port without a new key needs a key',
      () async {
        final MemorySecretStore secrets = MemorySecretStore();
        final OwnServiceStore store = OwnServiceStore(secrets);
        final OwnSaveSuccess saved = await store.save(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
        ) as OwnSaveSuccess;
        final String id = saved.service.id;

        for (final String url in <String>[
          'https://other.example.com/v1',
          'https://api.example.com:8443/v1',
        ]) {
          final OwnSaveResult result = await store.save(id: id, url: url);
          expect(result, isA<OwnSaveFailure>(), reason: url);
          expect(
            (result as OwnSaveFailure).status,
            OwnTestStatus.needsKey,
            reason: url,
          );
        }

        final OwnSaveSuccess sameOrigin = await store.save(
          id: id,
          url: 'https://api.example.com/v2',
        ) as OwnSaveSuccess;
        expect(sameOrigin.service.id, id);
        expect(sameOrigin.service.hasKey, isTrue);

        final String newKey = 'NEWKEY-0123456789abcdef';
        final OwnSaveSuccess moved = await store.save(
          id: id,
          url: 'https://other.example.com/v1',
          key: newKey,
        ) as OwnSaveSuccess;
        expect(moved.service.id, id);
        expect((await store.loadAll()).single.key, newKey);

        final OwnSaveSuccess home = await store.save(
          url: 'http://localhost:11434/v1',
          key: kFakeKey,
        ) as OwnSaveSuccess;
        final OwnSaveFailure scheme = await store.save(
          id: home.service.id,
          url: 'https://localhost:11434/v1',
        ) as OwnSaveFailure;
        expect(scheme.status, OwnTestStatus.needsKey);
      },
    );
  });

  group('remove, restore and clear', () {
    test('remove gives an undo handle that restores once', () async {
      final MemorySecretStore secrets = MemorySecretStore();
      final OwnServiceStore store = OwnServiceStore(secrets);
      await store.save(
        url: 'https://a.example.com/v1',
        key: kFakeKey,
        name: 'A',
      );
      await store.save(
        url: 'https://b.example.com/v1',
        key: kFakeKey,
        name: 'B',
      );
      final List<OwnService> all = await store.loadAll();
      final String idA = all[0].id;
      final String idB = all[1].id;

      final RemovedOwnService missing = await store.remove('own_missing');
      expect(missing.removed, isFalse);
      expect(await missing.restore(), isFalse);
      expect(await store.loadAll(), hasLength(2));

      final RemovedOwnService removed = await store.remove(idA);
      expect(removed.removed, isTrue);
      expect(removed.toString(), isNot(contains(kFakeKey)));
      expect(removed.toString(), isNot(contains('a.example.com')));
      expect((await store.loadAll()).map((OwnService s) => s.id), <String>[
        idB,
      ]);

      expect(await removed.restore(), isTrue);
      expect((await store.loadAll()).map((OwnService s) => s.id), <String>[
        idA,
        idB,
      ]);
      expect(await removed.restore(), isFalse);
    });

    test('clear deletes the stored value and emits an empty list', () async {
      final MemorySecretStore secrets = MemorySecretStore();
      final OwnServiceStore store = OwnServiceStore(secrets);
      await store.save(url: 'https://a.example.com/v1', key: kFakeKey);
      await store.save(url: 'https://b.example.com/v1', key: kFakeKey);
      final List<List<OwnServiceView>> events = <List<OwnServiceView>>[];
      final sub = store.watch().listen(events.add);
      await store.clear();
      expect(secrets.data.containsKey(OwnServiceStore.storageKey), isFalse);
      expect(await store.loadAll(), isEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(events.last, isEmpty);
      await sub.cancel();
      store.dispose();
    });
  });
}
