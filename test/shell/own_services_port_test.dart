import 'dart:async';

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/voice/src/voice_service.dart';
import 'package:aurora/shell/ports/own_services_port.dart';
import 'package:aurora/ui/settings/keys_pane.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../agent/remote/support.dart';
import 'support.dart';

final class _Rig {
  _Rig({List<Reply> replies = const <Reply>[]}) {
    secrets = MemorySecretStore();
    store = OwnServiceStore(secrets);
    script = Script(replies);
    tester = OwnServiceTester(
      transport: transportFor(script.client),
      store: store,
    );
    data = shellEnvData();
    settings = SettingsRepository(data.db, data.ctx);
    port = AuroraOwnServicesPort(
      store: store,
      tester: tester,
      settings: settings,
    );
  }

  late final MemorySecretStore secrets;
  late final OwnServiceStore store;
  late final Script script;
  late final OwnServiceTester tester;
  late final Env data;
  late final SettingsRepository settings;
  late final AuroraOwnServicesPort port;

  Future<void> close() async {
    store.dispose();
    await data.close();
  }
}

Future<OwnSaveSuccess> _save(
  AuroraOwnServicesPort port, {
  String url = 'https://api.example.com/v1',
  String? key = kFakeKey,
  String name = 'Example',
}) async {
  final OwnSaveResult result = await port.save(url: url, key: key, name: name);
  return result as OwnSaveSuccess;
}

void main() {
  group('list and watch', () {
    test('list returns saved views and watch emits changes', () async {
      final _Rig rig = _Rig();
      addTearDown(rig.close);

      expect(await rig.port.list(), isEmpty);

      final List<List<OwnServiceView>> events = <List<OwnServiceView>>[];
      final StreamSubscription<List<OwnServiceView>> sub = rig.port
          .watch()
          .listen(events.add);

      final OwnSaveSuccess saved = await _save(rig.port);
      final List<OwnServiceView> listed = await rig.port.list();
      expect(listed, hasLength(1));
      expect(listed.single.id, saved.service.id);
      expect(listed.single.name, 'Example');
      expect(listed.single.hasKey, isTrue);
      expect(listed.single.keyLast4, kFakeKey.substring(kFakeKey.length - 4));
      expect(listed.single.toString(), isNot(contains(kFakeKey)));
      expect(listed.single.toString(), isNot(contains('api.example.com')));

      await rig.port.remove(saved.service.id);
      await Future<void>.delayed(Duration.zero);

      expect(events, isNotEmpty);
      expect(events.first.map((OwnServiceView v) => v.id), [saved.service.id]);
      expect(events.last, isEmpty);
      await sub.cancel();
    });
  });

  group('connect and checks', () {
    test('connect returns the model list', () async {
      final _Rig rig = _Rig(
        replies: <Reply>[
          (_) => jsonReply(<String, Object?>{
            'data': <Object?>[
              <String, Object?>{'id': 'chat-1'},
            ],
          }),
        ],
      );
      addTearDown(rig.close);

      final OwnConnectResult result = await rig.port.connect(
        url: 'https://api.example.com/v1',
        key: kFakeKey,
      );

      expect(result.status, OwnTestStatus.works);
      expect(result.models.single.id, 'chat-1');
      expect(result.hasModelList, isTrue);
    });

    test('each check delegates to the tester', () async {
      final _Rig rig = _Rig(
        replies: <Reply>[
          (_) => jsonReply(textBody(AiService.own, 'OK')),
          (_) => jsonReply(textBody(AiService.own, 'green and yellow')),
          (_) => http.Response.bytes(
            const <int>[0x49, 0x44, 0x33, 0x04, 0x00],
            200,
            headers: const <String, String>{'content-type': 'audio/mpeg'},
          ),
          (_) => jsonReply(<String, Object?>{'text': ''}),
        ],
      );
      addTearDown(rig.close);

      expect(
        await rig.port.checkAnswers(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: 'chat-1',
        ),
        OwnTestStatus.works,
      );

      expect(
        await rig.port.checkPhotos(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: 'vision-1',
        ),
        OwnTestStatus.works,
      );

      final OwnSpeakCheckResult speak = await rig.port.checkSpeaks(
        url: 'https://api.example.com/v1',
        key: kFakeKey,
        model: 'tts-1',
      );
      expect(speak.status, OwnTestStatus.works);
      expect(speak.audio, isNotEmpty);

      expect(
        await rig.port.checkHears(
          url: 'https://api.example.com/v1',
          key: kFakeKey,
          model: 'hear-1',
        ),
        OwnTestStatus.works,
      );

      expect(rig.script.requests, hasLength(4));
      for (final http.Request req in rig.script.requests) {
        expect(req.headers['Authorization'], 'Bearer $kFakeKey');
        expect(req.url.toString(), isNot(contains(kFakeKey)));
      }
    });
  });

  group('save and key rule', () {
    test('save new and change keeps the service', () async {
      final _Rig rig = _Rig();
      addTearDown(rig.close);

      final OwnSaveSuccess first = await _save(rig.port, name: 'First');
      final OwnSaveSuccess changed = await rig.port.save(
        id: first.service.id,
        url: 'https://api.example.com/v1',
        name: 'Changed',
        updateAi: true,
        ai: 'model-x',
      ) as OwnSaveSuccess;

      expect(changed.service.id, first.service.id);
      expect(changed.service.name, 'Changed');
      expect(changed.service.ai, 'model-x');
      expect(changed.service.hasKey, isTrue);
      expect(await rig.port.list(), hasLength(1));
    });

    test('saved key is not sent to a different address', () async {
      final _Rig rig = _Rig(
        replies: <Reply>[(_) => jsonReply(textBody(AiService.own, 'OK'))],
      );
      addTearDown(rig.close);
      final OwnSaveSuccess saved = await _save(rig.port);

      // A different host means the saved key must not be reused; no request.
      final OwnTestStatus status = await rig.port.checkAnswers(
        url: 'https://evil.example.com/v1',
        existingId: saved.service.id,
        model: 'chat-1',
      );

      expect(status, OwnTestStatus.needsKey);
      expect(rig.script.requests, isEmpty);

      // Same origin but different path may reuse the saved key (store rule).
      final OwnTestStatus sameOrigin = await rig.port.checkAnswers(
        url: 'https://api.example.com/v2',
        existingId: saved.service.id,
        model: 'chat-1',
      );
      expect(sameOrigin, OwnTestStatus.works);
      expect(rig.script.requests, hasLength(1));
      expect(
        rig.script.requests.single.headers['Authorization'],
        'Bearer $kFakeKey',
      );
    });
  });

  group('remove and restore', () {
    test(
      'remove resets chosen settings and restore brings them back',
      () async {
        final _Rig rig = _Rig();
        addTearDown(rig.close);
        final OwnSaveSuccess saved = await _save(rig.port);
        final String id = saved.service.id;
        await rig.settings.setString(kPreferredAgentSetting, id);
        await rig.settings.setString(kVoiceServiceSetting, id);

        final OwnServiceRemoval? removal = await rig.port.remove(id);

        expect(removal, isNotNull);
        expect(removal!.removed, isTrue);
        expect(await rig.port.list(), isEmpty);
        expect(await rig.settings.getString(kPreferredAgentSetting), 'builtin');
        expect(await rig.settings.getString(kVoiceServiceSetting), 'phone');

        expect(await removal.restore(), isTrue);
        final List<OwnServiceView> restored = await rig.port.list();
        expect(restored, hasLength(1));
        expect(restored.single.id, id);
        expect(restored.single.hasKey, isTrue);
        expect(await rig.settings.getString(kPreferredAgentSetting), id);
        expect(await rig.settings.getString(kVoiceServiceSetting), id);

        // Once.
        expect(await removal.restore(), isFalse);
      },
    );

    test('restore leaves a newer choice alone', () async {
      final _Rig rig = _Rig();
      addTearDown(rig.close);
      final OwnSaveSuccess saved = await _save(rig.port);
      final String id = saved.service.id;
      await rig.settings.setString(kPreferredAgentSetting, id);
      await rig.settings.setString(kVoiceServiceSetting, id);

      final OwnServiceRemoval removal = (await rig.port.remove(id))!;

      // User chose something else since removal.
      await rig.settings.setString(kPreferredAgentSetting, 'claude');
      await rig.settings.setString(kVoiceServiceSetting, 'eleven');

      expect(await removal.restore(), isTrue);
      expect(await rig.port.list(), hasLength(1));
      expect(await rig.settings.getString(kPreferredAgentSetting), 'claude');
      expect(await rig.settings.getString(kVoiceServiceSetting), 'eleven');
    });

    test('remove only resets settings that pointed to the service', () async {
      final _Rig rig = _Rig();
      addTearDown(rig.close);
      final OwnSaveSuccess saved = await _save(rig.port);
      final String id = saved.service.id;
      await rig.settings.setString(kPreferredAgentSetting, 'claude');
      await rig.settings.setString(kVoiceServiceSetting, 'eleven');

      final OwnServiceRemoval removal = (await rig.port.remove(id))!;
      expect(await rig.settings.getString(kPreferredAgentSetting), 'claude');
      expect(await rig.settings.getString(kVoiceServiceSetting), 'eleven');

      expect(await removal.restore(), isTrue);
      expect(await rig.settings.getString(kPreferredAgentSetting), 'claude');
      expect(await rig.settings.getString(kVoiceServiceSetting), 'eleven');
    });

    test('removing a missing service returns null', () async {
      final _Rig rig = _Rig();
      addTearDown(rig.close);
      expect(await rig.port.remove('own_missing'), isNull);
    });
  });
}
