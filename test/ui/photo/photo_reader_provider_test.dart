import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/photo/photo_reader_provider.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../data/helpers.dart';

class _Keys implements KeyStore {
  _Keys(this.saved, {this.broken = false});

  final Map<String, String> saved;
  final bool broken;

  @override
  List<KeyProviderInfo> get providers => keyProviderCatalog;

  @override
  Future<Map<String, String>> savedKeys() async {
    if (broken) throw StateError('secure storage unavailable');
    return Map<String, String>.of(saved);
  }

  @override
  Future<KeySaveResult> save(String providerId, String key) async =>
      throw UnimplementedError();

  @override
  Future<void> remove(String providerId) async {}

  @override
  Future<bool> test(String providerId) async => false;
}

OwnServiceView _own({String? ai, String? see}) => OwnServiceView(
  id: 'own_1',
  name: 'Home server',
  url: 'https://api.example.com/v1',
  keyLast4: null,
  hasKey: false,
  found: const <OwnModel>[],
  ai: ai,
  see: see,
);

ProviderContainer _container(
  Env env, {
  KeyStore? keys,
  Future<List<OwnServiceView>> Function()? own,
}) {
  return ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      if (keys != null) keyStoreProvider.overrideWithValue(keys),
      if (own != null) savedOwnServicesProvider.overrideWithValue(own),
    ],
  );
}

void main() {
  test('with no app wiring nobody reads photos', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    expect(await container.read(photoReaderProvider)(), isNull);
  });

  test('a chosen service with a saved key reads photos', () async {
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString('preferredAgent', 'claude');
    final ProviderContainer container = _container(
      env,
      keys: _Keys(<String, String>{'claude': 'k3y4'}),
    );
    addTearDown(container.dispose);

    expect(await container.read(photoReaderProvider)(), 'Claude');
  });

  test('built in calls nobody even with a saved key', () async {
    final Env env = Env();
    addTearDown(env.close);
    final ProviderContainer container = _container(
      env,
      keys: _Keys(<String, String>{'claude': 'k3y4'}),
    );
    addTearDown(container.dispose);

    expect(await container.read(photoReaderProvider)(), isNull);
  });

  test('a chosen service with no saved key cannot read photos', () async {
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString('preferredAgent', 'claude');
    final ProviderContainer container = _container(env, keys: _Keys({}));
    addTearDown(container.dispose);

    expect(await container.read(photoReaderProvider)(), isNull);
  });

  test('an own service with a photo model reads photos', () async {
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString('preferredAgent', 'own_1');
    final ProviderContainer container = _container(
      env,
      keys: _Keys(<String, String>{}),
      own: () async => <OwnServiceView>[_own(ai: 'chat', see: 'vision')],
    );
    addTearDown(container.dispose);

    expect(await container.read(photoReaderProvider)(), 'Home server');
  });

  test('an own service with no photo model falls back only when on', () async {
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString('preferredAgent', 'own_1');
    Future<List<OwnServiceView>> own() async => <OwnServiceView>[
      _own(ai: 'chat'),
    ];
    final _Keys keys = _Keys(<String, String>{'claude': 'k3y4'});

    final ProviderContainer fallbackOn = _container(env, keys: keys, own: own);
    addTearDown(fallbackOn.dispose);
    expect(await fallbackOn.read(photoReaderProvider)(), 'Claude');

    await env.settings.setBool(SettingKeys.keyFallback, false);
    final ProviderContainer fallbackOff = _container(env, keys: keys, own: own);
    addTearDown(fallbackOff.dispose);
    expect(await fallbackOff.read(photoReaderProvider)(), isNull);
  });

  test('an unknown own service id cannot read photos', () async {
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString('preferredAgent', 'own_missing');
    final ProviderContainer container = _container(
      env,
      keys: _Keys(<String, String>{'claude': 'k3y4'}),
      own: () async => <OwnServiceView>[_own(see: 'vision')],
    );
    addTearDown(container.dispose);

    expect(await container.read(photoReaderProvider)(), isNull);
  });

  test('a failed key read counts as no reader', () async {
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString('preferredAgent', 'claude');
    final ProviderContainer container = _container(
      env,
      keys: _Keys(<String, String>{'claude': 'k3y4'}, broken: true),
    );
    addTearDown(container.dispose);

    expect(await container.read(photoReaderProvider)(), isNull);
  });

  test('a failed own service read counts as no reader', () async {
    final Env env = Env();
    addTearDown(env.close);
    await env.settings.setString('preferredAgent', 'own_1');
    final ProviderContainer container = _container(
      env,
      keys: _Keys(<String, String>{}),
      own: () async => throw StateError('secure storage unavailable'),
    );
    addTearDown(container.dispose);

    expect(await container.read(photoReaderProvider)(), isNull);
  });

  test('each call reads settings and keys again', () async {
    final Env env = Env();
    addTearDown(env.close);
    final _Keys keys = _Keys(<String, String>{});
    final ProviderContainer container = _container(env, keys: keys);
    addTearDown(container.dispose);
    final PhotoReaderLookup lookup = container.read(photoReaderProvider);

    expect(await lookup(), isNull);
    await env.settings.setString('preferredAgent', 'claude');
    expect(await lookup(), isNull);
    keys.saved['claude'] = 'k3y4';
    expect(await lookup(), 'Claude');
    await env.settings.setString('preferredAgent', 'builtin');
    expect(await lookup(), isNull);
  });
}
