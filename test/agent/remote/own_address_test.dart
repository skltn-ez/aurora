import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';

OwnAddressValid _valid(String raw) {
  final OwnAddressResult result = parseOwnAddress(raw);
  expect(result, isA<OwnAddressValid>(), reason: raw);
  return result as OwnAddressValid;
}

OwnAddressInvalid _invalid(String raw, OwnAddressProblem problem) {
  final OwnAddressResult result = parseOwnAddress(raw);
  expect(result, isA<OwnAddressInvalid>(), reason: raw);
  final OwnAddressInvalid invalid = result as OwnAddressInvalid;
  expect(invalid.problem, problem, reason: raw);
  return invalid;
}

void main() {
  group('public addresses', () {
    test('https addresses are normalized and named from the host', () {
      final OwnAddressValid result = _valid('https://api.example.com/v1');
      expect(result.url, 'https://api.example.com/v1');
      expect(result.uri.host, 'api.example.com');
      expect(result.uri.path, '/v1');
      expect(result.name, 'Example');
      expect(result.isHome, isFalse);
      expect(
        _valid('  https://api.example.com/v1/  ').url,
        'https://api.example.com/v1',
      );
      expect(_valid('https://api.example.com/').url, 'https://api.example.com');
      expect(
        _valid('https://api.example.com:8443/v1').url,
        'https://api.example.com:8443/v1',
      );
      expect(_valid('https://api.example.com:8443/v1').uri.port, 8443);
      expect(_valid('https://api.example.com:443/v1').uri.port, 443);
    });

    test('lookalike private host names are public, not home', () {
      expect(_valid('https://10.evil.com/v1').isHome, isFalse);
      expect(_valid('https://192.168.1.1.evil.com/v1').isHome, isFalse);
      expect(_valid('https://172.32.0.1/v1').isHome, isFalse);
      expect(_valid('https://172.15.0.1/v1').isHome, isFalse);
      expect(_valid('https://169.254.1.1.evil.com/v1').isHome, isFalse);
      expect(_valid('https://[2001:db8::1]/v1').isHome, isFalse);
    });

    test('a single-label https host is accepted', () {
      final OwnAddressValid result = _valid('https://intranet/v1');
      expect(result.isHome, isFalse);
      expect(result.name, 'Intranet');
    });
  });

  test('a key only travels over https or stays on this device', () {
    for (final String url in <String>[
      'https://api.example.com/v1',
      'https://192.168.1.20/v1',
      'http://localhost:11434/v1',
      'http://127.0.0.1:8080',
      'http://[::1]:8080',
    ]) {
      expect(keyMayTravel(Uri.parse(url)), isTrue, reason: url);
    }
    for (final String url in <String>[
      'http://192.168.1.20:8080/v1',
      'http://10.0.0.5',
      'http://my-pc.local',
      'http://127.0.0.1.example.com',
      'http://localhost.example.com',
      'http://[fe80::1]',
      'http://[::]',
    ]) {
      final Uri uri = Uri.parse(url);
      expect(keyMayTravel(uri), isFalse, reason: url);
      expect(
        withoutOpenKey(uri, const <String, String>{
          'Authorization': 'Bearer x',
          'content-type': 'a',
        }),
        const <String, String>{'content-type': 'a'},
      );
    }
  });

  group('home addresses', () {
    test('localhost and RFC 1918/loopback/link-local hosts allow http', () {
      final List<String> allowed = <String>[
        'http://localhost',
        'http://localhost:11434/v1',
        'http://127.0.0.1:8080/v1',
        'http://127.9.8.7',
        'http://10.0.0.5',
        'http://172.16.5.4',
        'http://172.31.0.1',
        'http://192.168.1.1',
        'http://169.254.10.1',
        'http://server.local/v1',
        'https://server.local/v1',
      ];
      for (final String raw in allowed) {
        final OwnAddressValid result = _valid(raw);
        expect(result.isHome, isTrue, reason: raw);
        expect(result.name, 'My server', reason: raw);
      }
      expect(_valid('http://localhost:11434').url, 'http://localhost:11434');
    });

    test('IPv6 home ranges allow http and public IPv6 does not', () {
      for (final String raw in <String>[
        'http://[::1]',
        'http://[::1]:11434/v1',
        'http://[fe80::1]/v1',
        'http://[fc00::1]/v1',
        'http://[fd12:3456::1]/v1',
        'http://[::ffff:c0a8:101]/v1',
        'https://[::1]/v1',
      ]) {
        final OwnAddressValid result = _valid(raw);
        expect(result.isHome, isTrue, reason: raw);
        expect(result.url, contains('['), reason: raw);
      }
      expect(_valid('http://[::1]:11434/v1').url, 'http://[::1]:11434/v1');
      final OwnAddressValid publicV6 = _valid('https://[2001:db8::1]/v1');
      expect(publicV6.isHome, isFalse);
      expect(publicV6.url, 'https://[2001:db8::1]/v1');
    });
  });

  group('http is refused for public hosts', () {
    test('public and lookalike hosts get notHttps', () {
      for (final String raw in <String>[
        'http://api.example.com/v1',
        'http://10.evil.com',
        'http://192.168.1.1.evil.com',
        'http://172.32.0.1',
        'http://172.15.0.1',
        'http://169.254.1.1.evil.com',
        'http://localhost.evil.com',
        'http://evil.local.attacker.com',
        'http://[2001:db8::1]',
        'http://[::ffff:808:808]',
      ]) {
        _invalid(raw, OwnAddressProblem.notHttps);
      }
    });
  });

  group('pasted endpoints are stripped', () {
    test('known suffixes become the base address', () {
      final Map<String, String> cases = <String, String>{
        'https://api.example.com/v1/chat/completions':
            'https://api.example.com/v1',
        'https://api.example.com/v1/chat/completions/':
            'https://api.example.com/v1',
        'https://api.example.com/v1/models': 'https://api.example.com/v1',
        'https://api.example.com/v1/responses': 'https://api.example.com/v1',
        'https://api.example.com/v1/audio/speech': 'https://api.example.com/v1',
        'https://api.example.com/v1/audio/transcriptions':
            'https://api.example.com/v1',
        'https://api.example.com/chat/completions': 'https://api.example.com',
        'https://api.example.com/models': 'https://api.example.com',
        'https://api.example.com/v1/MODELS': 'https://api.example.com/v1',
        'https://api.example.com/v1beta/models':
            'https://api.example.com/v1beta',
        'https://api.example.com/v1/chat/completions/extra':
            'https://api.example.com/v1/chat/completions/extra',
      };
      cases.forEach((String raw, String expected) {
        expect(_valid(raw).url, expected, reason: raw);
      });
    });
  });

  group('bad addresses are refused', () {
    test('bad shapes give badAddress', () {
      for (final String raw in <String>[
        '',
        '   ',
        'not a url',
        'api.example.com/v1',
        'ftp://api.example.com/v1',
        'file:///tmp/model',
        'https://',
        'http://',
        'https:///v1',
        'https://user@api.example.com/v1',
        'https://user:pass@api.example.com/v1',
        'http://user@localhost:11434',
        'user@host',
        'https://api.example.com?key=1',
        'https://api.example.com/v1?x=1',
        'https://api.example.com#frag',
        'https://api.example.com/v1#frag',
        'https://api example.com/v1',
        'https://api.example.com/v1 with space',
        'https://api.example.com:0',
        'https://api.example.com:99999',
        'https://api.example.com:abc',
        'https://[::1',
        'https://.example.com',
        'https://example.com.',
        'https://example..com',
      ]) {
        _invalid(raw, OwnAddressProblem.badAddress);
      }
    });
  });

  group('home host checks', () {
    test('isHomeHost matches only real private/local hosts', () {
      for (final String host in <String>[
        'localhost',
        'server.local',
        '127.0.0.1',
        '10.1.2.3',
        '172.16.0.1',
        '172.31.255.255',
        '192.168.0.1',
        '169.254.1.1',
        '::1',
        'fe80::1',
        'fc00::1',
        'fd00::1',
      ]) {
        expect(isHomeHost(host), isTrue, reason: host);
      }
      for (final String host in <String>[
        '',
        'localhost.example.com',
        '10.evil.com',
        '192.168.1.1.evil.com',
        '172.15.0.1',
        '172.32.0.1',
        '169.254.1.1.evil.com',
        '8.8.8.8',
        '2001:db8::1',
        '.local',
        'bad..local',
      ]) {
        expect(isHomeHost(host), isFalse, reason: host);
      }
    });
  });

  group('origin and endpoint helpers', () {
    test('same origin compares scheme, host and effective port', () {
      expect(
        sameOwnUrlOrigin(
          'https://api.example.com/v1',
          'https://api.example.com/v2',
        ),
        isTrue,
      );
      expect(
        sameOwnOrigin(
          Uri.parse('https://api.example.com/v1'),
          Uri.parse('https://api.example.com:443/v2'),
        ),
        isTrue,
      );
      expect(
        sameOwnUrlOrigin(
          'https://api.example.com/v1',
          'http://api.example.com/v1',
        ),
        isFalse,
      );
      expect(
        sameOwnUrlOrigin(
          'https://api.example.com/v1',
          'https://api.example.com:8443/v1',
        ),
        isFalse,
      );
      expect(
        sameOwnUrlOrigin(
          'https://api.example.com/v1',
          'https://other.example.com/v1',
        ),
        isFalse,
      );
    });

    test('ownEndpointUri keeps the base path and origin', () {
      final Uri base = Uri.parse('https://api.example.com/v1');
      expect(
        ownEndpointUri(base, '/models').toString(),
        'https://api.example.com/v1/models',
      );
      expect(
        ownEndpointUri(base, 'chat').toString(),
        'https://api.example.com/v1/chat',
      );
    });

    test('toString never contains the raw address', () {
      final OwnAddressValid valid = _valid(
        'https://private-host.example.com/v1',
      );
      expect(valid.toString(), isNot(contains('private-host')));
      expect(valid.toString(), isNot(contains('/v1')));
      final OwnAddressInvalid invalid = _invalid(
        'https://private-host.example.com/v1?x=1',
        OwnAddressProblem.badAddress,
      );
      expect(invalid.toString(), isNot(contains('private-host')));
    });
  });
}
