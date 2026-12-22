import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/shell/ports/key_store_port.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../agent/remote/support.dart';

const String _voiceKey = 'VOICEKEY-0123456789abcdef';

/// A store, vault and port whose network answers [status] to every request.
({AuroraKeyStore keys, MemorySecretStore secrets, List<http.Request> sent})
_port({int status = 200}) {
  final List<http.Request> sent = <http.Request>[];
  final MemorySecretStore secrets = MemorySecretStore();
  final http.Client client = MockClient((http.Request request) async {
    sent.add(request);
    return http.Response('{}', status);
  });
  final KeyVault vault = KeyVault(
    store: secrets,
    transport: AiTransport(client: client),
  );
  return (keys: AuroraKeyStore(vault), secrets: secrets, sent: sent);
}

void main() {
  test('an ElevenLabs key is tested, kept, shown and removed', () async {
    final port = _port();

    final KeySaveResult saved = await port.keys.save('eleven', _voiceKey);

    expect(saved, isA<KeySaved>());
    expect((saved as KeySaved).last4, 'cdef');
    final http.Request probe = port.sent.single;
    expect(probe.method, 'GET');
    expect(probe.url.toString(), 'https://api.elevenlabs.io/v1/user');
    expect(probe.headers['xi-api-key'], _voiceKey);
    expect(await port.keys.savedKeys(), <String, String>{'eleven': 'cdef'});

    await port.keys.remove('eleven');
    expect(await port.keys.savedKeys(), isEmpty);
  });

  test('a Deepgram key is tested with the Token header', () async {
    final port = _port();

    final KeySaveResult saved = await port.keys.save('deepgram', _voiceKey);

    expect(saved, isA<KeySaved>());
    final http.Request probe = port.sent.single;
    expect(probe.url.toString(), 'https://api.deepgram.com/v1/projects');
    expect(probe.headers['Authorization'], 'Token $_voiceKey');
    expect(await port.keys.test('deepgram'), isTrue);
  });

  test(
    'a refused voice key is not kept and its text does not echo it',
    () async {
      final port = _port(status: 401);

      final KeySaveResult result = await port.keys.save('eleven', _voiceKey);

      expect(result, isA<KeyRejected>());
      expect((result as KeyRejected).message, isNot(contains(_voiceKey)));
      expect(port.secrets.data, isEmpty);
    },
  );

  test('a saved voice key never becomes an AI agent choice', () async {
    final port = _port();
    await port.keys.save('deepgram', _voiceKey);
    final KeyVault vault = port.keys.vault;

    expect(await vault.saved(), isEmpty);
    expect(await vault.readVoice(VoiceKeyProvider.deepgram), _voiceKey);
  });
}
