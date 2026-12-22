import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final class _FlakyStore implements SecretStore {
  final Map<String, String> data = <String, String>{};
  bool failRead = false;

  @override
  Future<String?> read(String key) async {
    if (failRead) throw StateError('storage unavailable');
    return data[key];
  }

  @override
  Future<void> write(String key, String value) async {
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    data.remove(key);
  }
}

final class _SlowStore implements SecretStore {
  static const Duration delay = Duration(milliseconds: 5);

  final Map<String, String> data = <String, String>{};

  @override
  Future<String?> read(String key) async {
    await Future<void>.delayed(delay);
    return data[key];
  }

  @override
  Future<void> write(String key, String value) async {
    await Future<void>.delayed(delay);
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    await Future<void>.delayed(delay);
    data.remove(key);
  }
}

void main() {
  group('storage failures and concurrent calls', () {
    test(
      'read failure stops save, remove and restore without writing',
      () async {
        final _FlakyStore secrets = _FlakyStore();
        final OwnServiceStore store = OwnServiceStore(secrets);
        final OwnSaveSuccess a = await store.save(
          url: 'https://a.example.com/v1',
          key: kFakeKey,
          name: 'A',
        ) as OwnSaveSuccess;
        final OwnSaveSuccess b = await store.save(
          url: 'https://b.example.com/v1',
          key: kFakeKey,
          name: 'B',
        ) as OwnSaveSuccess;
        final RemovedOwnService removed = await store.remove(b.service.id);

        secrets.failRead = true;
        expect(await store.loadAll(), isEmpty);
        await expectLater(
          store.save(url: 'https://c.example.com/v1', key: kFakeKey),
          throwsA(isA<StateError>()),
        );
        await expectLater(
          store.remove(a.service.id),
          throwsA(isA<StateError>()),
        );
        await expectLater(removed.restore(), throwsA(isA<StateError>()));

        secrets.failRead = false;
        expect((await store.loadAll()).map((OwnService s) => s.id), <String>[
          a.service.id,
        ]);
        expect(await removed.restore(), isTrue);
        expect((await store.loadAll()).map((OwnService s) => s.id), <String>[
          a.service.id,
          b.service.id,
        ]);
      },
    );

    test('two saves at once keep both services', () async {
      final OwnServiceStore store = OwnServiceStore(_SlowStore());
      await Future.wait(<Future<OwnSaveResult>>[
        store.save(url: 'https://a.example.com/v1', key: kFakeKey),
        store.save(url: 'https://b.example.com/v1', key: kFakeKey),
      ]);
      final List<OwnService> all = await store.loadAll();
      expect(all.map((OwnService s) => s.url).toSet(), <String>{
        'https://a.example.com/v1',
        'https://b.example.com/v1',
      });
    });

    test('remove and save at once keep both changes', () async {
      final OwnServiceStore store = OwnServiceStore(_SlowStore());
      final OwnSaveSuccess a = await store.save(
        url: 'https://a.example.com/v1',
        key: kFakeKey,
      ) as OwnSaveSuccess;
      await store.save(url: 'https://b.example.com/v1', key: kFakeKey);
      await Future.wait(<Future<Object?>>[
        store.remove(a.service.id),
        store.save(url: 'https://c.example.com/v1', key: kFakeKey),
      ]);
      final List<OwnService> all = await store.loadAll();
      expect(all.map((OwnService s) => s.url).toSet(), <String>{
        'https://b.example.com/v1',
        'https://c.example.com/v1',
      });
      expect(all, hasLength(2));
    });

    test('clear and save run one after another in call order', () async {
      final OwnServiceStore store = OwnServiceStore(_SlowStore());
      await store.save(url: 'https://a.example.com/v1', key: kFakeKey);
      await Future.wait(<Future<Object?>>[
        store.clear(),
        store.save(url: 'https://b.example.com/v1', key: kFakeKey),
      ]);
      expect((await store.loadAll()).single.url, 'https://b.example.com/v1');
      await Future.wait(<Future<Object?>>[
        store.save(url: 'https://c.example.com/v1', key: kFakeKey),
        store.clear(),
      ]);
      expect(await store.loadAll(), isEmpty);
    });
  });
}
