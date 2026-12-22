import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/ui/photo/photo_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../agent/remote/support.dart';

const String _otherKey = 'OTHERKEY-0123456789abcdef';

AiService? _keyedNamed(String agent) {
  for (final AiService service in <AiService>[
    AiService.claude,
    AiService.openai,
    AiService.gemini,
  ]) {
    if (service.name == agent) return service;
  }
  return null;
}

/// The same settings the app builds from `preferredAgent`.
RemoteOptions _optionsFor(String agent, bool keyFallback) {
  if (agent == 'builtin') {
    return RemoteOptions(keyFallback: keyFallback, builtIn: true);
  }
  final AiService? keyed = _keyedNamed(agent);
  if (keyed != null) {
    return RemoteOptions(keyFallback: keyFallback, preferred: keyed);
  }
  return RemoteOptions(
    keyFallback: keyFallback,
    preferred: AiService.own,
    ownServiceId: agent,
  );
}

OwnServiceView _own({
  String id = 'own-1',
  String name = 'Home server',
  String? see = 'vision-1',
  bool hasKey = false,
}) => OwnServiceView(
  id: id,
  name: name,
  url: 'https://api.example.com/v1',
  keyLast4: hasKey ? '3210' : null,
  hasKey: hasKey,
  found: const <OwnModel>[],
  ai: 'chat-1',
  see: see,
);

/// Runs the real [RemoteAgent.order] with `photo: true` for the same
/// settings, and checks that [photoReaderName] names its first service.
///
/// Own services are saved through the real store first, because their ids
/// are made there; [agentFor] then reads the id from the saved views.
Future<void> _expectParity({
  required String Function(List<OwnServiceView> own) agentFor,
  required Set<String> savedKeys,
  required bool keyFallback,
  Future<List<OwnServiceView>> Function(OwnServiceStore store)? addOwn,
}) async {
  final MemorySecretStore secrets = MemorySecretStore();
  final OwnServiceStore ownStore = OwnServiceStore(secrets);
  for (final AiService service in <AiService>[
    AiService.claude,
    AiService.openai,
    AiService.gemini,
  ]) {
    if (savedKeys.contains(service.name)) {
      secrets.data[KeyVault.storageKeyFor(service)] = kFakeKey;
    }
  }
  final List<OwnServiceView> own = addOwn == null
      ? const <OwnServiceView>[]
      : await addOwn(ownStore);
  final String agent = agentFor(own);

  final AiTransport transport = transportFor(Script(<Reply>[]).client);
  final RemoteAgent remote = RemoteAgent(
    vault: KeyVault(
      store: secrets,
      transport: transport,
      ownServices: ownStore,
    ),
    transport: transport,
    options: () async => _optionsFor(agent, keyFallback),
  );
  final List<AiService> order = await remote.order(null, true);

  final String? expected;
  if (order.isEmpty) {
    expected = null;
  } else if (order.first == AiService.own) {
    expected = own.firstWhere((OwnServiceView view) => view.id == agent).name;
  } else {
    expected = order.first.displayName;
  }

  expect(
    photoReaderName(
      agent: agent,
      savedKeys: savedKeys,
      keyFallback: keyFallback,
      own: own,
    ),
    expected,
    reason: 'agent: $agent, saved: $savedKeys, fallback: $keyFallback',
  );
}

void main() {
  group('built in and unknown choices', () {
    test('built in means nobody, even with keys saved', () {
      expect(
        photoReaderName(
          agent: 'builtin',
          savedKeys: <String>{'claude', 'openai', 'gemini'},
          keyFallback: true,
        ),
        isNull,
      );
    });

    test('an empty setting means nobody', () {
      expect(
        photoReaderName(
          agent: '',
          savedKeys: <String>{'claude'},
          keyFallback: true,
        ),
        isNull,
      );
    });

    test('an unknown or removed id means nobody, with fallback on or off', () {
      final List<OwnServiceView> own = <OwnServiceView>[
        _own(id: 'own-1', name: 'Home server'),
      ];
      for (final bool fallback in <bool>[true, false]) {
        expect(
          photoReaderName(
            agent: 'own-gone',
            savedKeys: <String>{'claude', 'gemini'},
            keyFallback: fallback,
            own: own,
          ),
          isNull,
        );
      }
    });

    test('the bare name "own" means nobody, as order() has no id', () {
      expect(
        photoReaderName(
          agent: 'own',
          savedKeys: <String>{'claude'},
          keyFallback: true,
          own: <OwnServiceView>[_own(id: 'own')],
        ),
        isNull,
      );
    });
  });

  group('a service that takes a key', () {
    test('the chosen service names itself when its key is saved', () {
      expect(
        photoReaderName(
          agent: 'claude',
          savedKeys: <String>{'claude'},
          keyFallback: true,
        ),
        'Claude',
      );
      expect(
        photoReaderName(
          agent: 'openai',
          savedKeys: <String>{'openai'},
          keyFallback: true,
        ),
        'OpenAI',
      );
      expect(
        photoReaderName(
          agent: 'gemini',
          savedKeys: <String>{'gemini'},
          keyFallback: true,
        ),
        'Gemini',
      );
    });

    test('the chosen service comes first even when every key is saved', () {
      expect(
        photoReaderName(
          agent: 'gemini',
          savedKeys: <String>{'claude', 'openai', 'gemini'},
          keyFallback: true,
        ),
        'Gemini',
      );
    });

    test('a chosen service without a saved key falls back in fixed order', () {
      // Claude chosen, its key is not saved, OpenAI and Gemini are: OpenAI.
      expect(
        photoReaderName(
          agent: 'claude',
          savedKeys: <String>{'openai', 'gemini'},
          keyFallback: true,
        ),
        'OpenAI',
      );
      expect(
        photoReaderName(
          agent: 'claude',
          savedKeys: <String>{'gemini'},
          keyFallback: true,
        ),
        'Gemini',
      );
    });

    test('the fallback switch does not change this choice', () {
      // order() only reads keyFallback after a call has failed.
      for (final bool fallback in <bool>[true, false]) {
        expect(
          photoReaderName(
            agent: 'claude',
            savedKeys: <String>{'gemini'},
            keyFallback: fallback,
          ),
          'Gemini',
        );
        expect(
          photoReaderName(
            agent: 'claude',
            savedKeys: <String>{},
            keyFallback: fallback,
          ),
          isNull,
        );
      }
    });

    test('voice ids in the saved keys are not services', () {
      expect(
        photoReaderName(
          agent: 'openai',
          savedKeys: <String>{'eleven', 'deepgram', 'phone'},
          keyFallback: true,
        ),
        isNull,
      );
      expect(
        photoReaderName(
          agent: 'openai',
          savedKeys: <String>{'openai', 'eleven'},
          keyFallback: true,
        ),
        'OpenAI',
      );
    });
  });

  group('a saved own service', () {
    test('one with a photo model reads photos and is named by the user', () {
      final List<OwnServiceView> own = <OwnServiceView>[
        _own(id: 'own-1', name: 'Home server', see: 'vision-1'),
      ];
      for (final bool fallback in <bool>[true, false]) {
        expect(
          photoReaderName(
            agent: 'own-1',
            savedKeys: <String>{'claude', 'gemini'},
            keyFallback: fallback,
            own: own,
          ),
          'Home server',
        );
      }
    });

    test('a home service with no key still reads photos', () {
      expect(
        photoReaderName(
          agent: 'own-1',
          savedKeys: <String>{},
          keyFallback: false,
          own: <OwnServiceView>[_own(id: 'own-1', hasKey: false)],
        ),
        'Home server',
      );
    });

    test('one without a photo model falls back while the switch is on', () {
      final List<OwnServiceView> own = <OwnServiceView>[
        _own(id: 'own-1', name: 'Home server', see: null),
      ];
      expect(
        photoReaderName(
          agent: 'own-1',
          savedKeys: <String>{'claude'},
          keyFallback: true,
          own: own,
        ),
        'Claude',
      );
      expect(
        photoReaderName(
          agent: 'own-1',
          savedKeys: <String>{'gemini', 'openai'},
          keyFallback: true,
          own: own,
        ),
        'OpenAI',
      );
      expect(
        photoReaderName(
          agent: 'own-1',
          savedKeys: <String>{},
          keyFallback: true,
          own: own,
        ),
        isNull,
      );
    });

    test('one without a photo model means nobody when fallback is off', () {
      expect(
        photoReaderName(
          agent: 'own-1',
          savedKeys: <String>{'claude', 'gemini'},
          keyFallback: false,
          own: <OwnServiceView>[_own(id: 'own-1', see: null)],
        ),
        isNull,
      );
    });

    test('an empty photo model counts as none', () {
      final List<OwnServiceView> own = <OwnServiceView>[
        _own(id: 'own-1', see: ''),
      ];
      expect(
        photoReaderName(
          agent: 'own-1',
          savedKeys: <String>{'gemini'},
          keyFallback: false,
          own: own,
        ),
        isNull,
      );
      expect(
        photoReaderName(
          agent: 'own-1',
          savedKeys: <String>{'gemini'},
          keyFallback: true,
          own: own,
        ),
        'Gemini',
      );
    });

    test('a name the user left blank still names a service', () {
      expect(
        photoReaderName(
          agent: 'own-1',
          savedKeys: <String>{},
          keyFallback: false,
          own: <OwnServiceView>[_own(id: 'own-1', name: '   ')],
        ),
        'OpenAI-compatible',
      );
    });

    test('the own list defaults to none', () {
      expect(
        photoReaderName(
          agent: 'own-1',
          savedKeys: <String>{'claude'},
          keyFallback: true,
        ),
        isNull,
      );
    });
  });

  group('same answer as RemoteAgent.order(photo: true)', () {
    test('built in', () async {
      await _expectParity(
        agentFor: (List<OwnServiceView> own) => 'builtin',
        savedKeys: <String>{'claude', 'openai'},
        keyFallback: true,
      );
    });

    test('a keyed choice with its key saved', () async {
      await _expectParity(
        agentFor: (List<OwnServiceView> own) => 'gemini',
        savedKeys: <String>{'claude', 'gemini'},
        keyFallback: true,
      );
    });

    test('a keyed choice whose key is not saved', () async {
      await _expectParity(
        agentFor: (List<OwnServiceView> own) => 'claude',
        savedKeys: <String>{'openai', 'gemini'},
        keyFallback: false,
      );
    });

    test('an own service with a photo model', () async {
      await _expectParity(
        agentFor: (List<OwnServiceView> own) => own.single.id,
        savedKeys: <String>{'claude'},
        keyFallback: true,
        addOwn: (OwnServiceStore store) async {
          final OwnSaveSuccess saved = await store.save(
            url: 'https://api.example.com/v1',
            key: kFakeKey,
            name: 'Home server',
            updateAi: true,
            ai: 'chat-1',
            see: 'vision-1',
          ) as OwnSaveSuccess;
          return <OwnServiceView>[saved.service];
        },
      );
    });

    test('an own service without a photo model, fallback on', () async {
      await _expectParity(
        agentFor: (List<OwnServiceView> own) => own.single.id,
        savedKeys: <String>{'gemini'},
        keyFallback: true,
        addOwn: (OwnServiceStore store) async {
          final OwnSaveSuccess saved = await store.save(
            url: 'https://api.example.com/v1',
            key: kFakeKey,
            name: 'Home server',
            updateAi: true,
            ai: 'chat-1',
          ) as OwnSaveSuccess;
          return <OwnServiceView>[saved.service];
        },
      );
    });

    test('an own service without a photo model, fallback off', () async {
      await _expectParity(
        agentFor: (List<OwnServiceView> own) => own.single.id,
        savedKeys: <String>{'claude'},
        keyFallback: false,
        addOwn: (OwnServiceStore store) async {
          final OwnSaveSuccess saved = await store.save(
            url: 'https://api.example.com/v1',
            key: _otherKey,
            name: 'Home server',
            updateAi: true,
            ai: 'chat-1',
          ) as OwnSaveSuccess;
          return <OwnServiceView>[saved.service];
        },
      );
    });

    test('a removed own service id', () async {
      await _expectParity(
        agentFor: (List<OwnServiceView> own) => 'own-removed',
        savedKeys: <String>{'claude'},
        keyFallback: true,
      );
    });
  });
}
