// The online key format is fixed by docs/ONLINE.md. These vectors were made
// outside this code with Python's hashlib.pbkdf2_hmac, hmac, HKDF and
// AESGCM, so a change to any byte fails here.
import 'dart:convert';

import 'package:aurora/online/core/crypto.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:flutter_test/flutter_test.dart';

const String _user = 'u-1234';
const String _passphrase = '  Aurora copy passphrase  ';
const int _epoch = 7;
const int _stamp = 1700000000123;

final List<int> _salt = List<int>.generate(16, (i) => i);
final List<int> _dataKey = List<int>.generate(32, (i) => i);
final List<int> _wrapNonce = List<int>.generate(12, (i) => 0x10 + i);
final List<int> _rowNonce = List<int>.generate(12, (i) => 0x20 + i);

const String _kekHex =
    'd660be1d72a4f26fc7d743e27a3631d6bade4c07b19cbe5dc39fc82b2dc673cc';
const String _rowsKeyHex =
    'a7a57616f0863ad81cde4d18139be4e6699a8ebb14c514864b9d7c586b43cce1';
const String _namesKeyHex =
    '664ef98595a304687c914ba424a2364056cf7320bc00af0cf38c01bf71a18b19';
const String _wrapped =
    'EBESExQVFhcYGRob00VFkFOOY3A6lLHNecpu1OeFtBCzE7Cuo6BxncRlcpUxhfyqbNLeezFIIwJKu4VO';
const String _k = 'A1a0B_R7bQ-XxUQQNnBjN_-MJDpUcg1RmKmfKazv0DA';
const String _body =
    'ICEiIyQlJicoKSoryMEiSCa8yHuKOl8mPI1poDWor_a93UoDwAUwNU54x21qrryWr0f9_zZ6Zwd3Qamsz3JgBQjPhAiQLA8FnEQ30kCGZ8zYfayDuhmR5Ip-3BsCmCD_ApzgADdYOWDtYPYhgSkL76MN1P_E0PxPBOIM4iU0uLkYGo3qpG8F1zZsB5buSS7l3EPxvbbtP5e3VlKWxGY6PwpstSWLFodqRIGrPQjpCargsjYGGCHJnNVWrjrWaQPehymz7ndOO2uneQLl-Y9Tg4APGDFKuHPaYIPsWzP6ig2L3DDkUhZOsH9uqkP6BkV3AdJ2GJ2flLVpncTl36yLpPnkqhhFK9ROi1jl8sAtINUDwztSYvSunqbg7We0haSZkyqSSU6yVq2xo5zn2c7gjXRlGwv_XYV6YutU4O-9UJ8GPGSQQASGtnYtiR-LrcUI2tSYSJhTyh9LzScbc9R9S-HtGSrKj7BJW2X3uM-fo_up8F2Euri8SFry-yG0_3ZhqzlynLMIgtb9T9Waf9SdYKCZ5Dw4YMfVvllyenwN-joSDMuTq1ARoNKta9tbeJlh8eVbRrbcMI6hlREd4fgSctSZYh5eqoXAFkLW3lqaZ-BAPc08WJPOjP5MkHDR5fHD7MpibPCjBz3HQBIUmFjW7fqEUsrM7srkjE9IbeqlpcO324tdziiW1LYCPJ4pahl63GVmXJqgB7-oth-c';
const String _textHash =
    'c4c31f37c355fb9949ec151ee0f73e3a9ddd9eac5cee961c71110c62dbf04e4d';

const Map<String, Object?> _task = <String, Object?>{
  'id': 't1',
  'title': 'Buy milk',
  'day': '2026-12-24',
  'time_minutes': 540,
  'time_zone': null,
  'reminder_lead_minutes': 10,
  'repeat': '',
  'group_id': null,
  'done': false,
  'source': 'user',
  'created_at_utc': '2026-12-24T08:00:00.000Z',
  'updated_at_utc': '2026-12-24T08:00:00.000Z',
};

List<int> _fromHex(String hex) => <int>[
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('KEK matches the outside vector', () async {
    final kek = await deriveKek(
      passphrase: _passphrase,
      salt: _salt,
      rounds: kOnlineKdfDefaultRounds,
    );
    expect(_hex(kek), _kekHex);
  });

  test('HKDF gives the rows and names keys', () async {
    final keys = await OnlineKeys.fromDataKey(_dataKey);
    expect(_hex(await keys.rowsKey.extractBytes()), _rowsKeyHex);
    expect(_hex(await keys.namesKey.extractBytes()), _namesKeyHex);
  });

  test(
    'wrap matches the outside vector and opens with the right user',
    () async {
      final wrapped = await wrapDataKey(
        kek: _fromHex(_kekHex),
        dataKey: _dataKey,
        userId: _user,
        nonce: _wrapNonce,
      );
      expect(wrapped, _wrapped);
      final opened = await openWrapped(
        wrapped: _wrapped,
        kek: _fromHex(_kekHex),
        userId: _user,
      );
      expect(opened, _dataKey);
    },
  );

  test('a changed byte, user or passphrase does not open the wrap', () async {
    final raw = tryB64url(_wrapped)!;
    final changed = List<int>.of(raw);
    changed[raw.length - 1] ^= 1;
    await expectLater(
      openWrapped(
        wrapped: b64url(changed),
        kek: _fromHex(_kekHex),
        userId: _user,
      ),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.wrongPassphrase,
        ),
      ),
    );
    await expectLater(
      openWrapped(
        wrapped: _wrapped,
        kek: _fromHex(_kekHex),
        userId: 'someone-else',
      ),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.wrongPassphrase,
        ),
      ),
    );

    // A real wrong passphrase, through the KDF.
    final wrongKek = await deriveKek(
      passphrase: 'Not the passphrase',
      salt: _salt,
      rounds: kOnlineKdfMinRounds,
    );
    await expectLater(
      openWrapped(wrapped: _wrapped, kek: wrongKek, userId: _user),
      throwsA(
        isA<OnlineException>().having(
          (e) => e.problem,
          'problem',
          OnlineProblem.wrongPassphrase,
        ),
      ),
    );
  });

  test('the name, row and hash match the outside vectors', () async {
    final keys = await OnlineKeys.fromDataKey(_dataKey);
    final k = await rowName(
      keys: keys,
      table: 'tasks',
      primaryKey: <Object?>['t1'],
    );
    expect(k, _k);
    expect(k.length, 43);

    final text = buildRowText(
      table: 'tasks',
      primaryKey: <Object?>['t1'],
      data: _task,
    );
    expect(utf8.encode(text).length, 512);
    expect(hashText(text), _textHash);

    final sealed = await sealRow(
      keys: keys,
      userId: _user,
      epoch: _epoch,
      table: 'tasks',
      primaryKey: <Object?>['t1'],
      data: _task,
      stamp: _stamp,
      nonce: _rowNonce,
    );
    expect(sealed.k, _k);
    expect(sealed.body, _body);
    expect(sealed.textHash, _textHash);

    final opened = await openRow(
      keys: keys,
      userId: _user,
      epoch: _epoch,
      k: _k,
      stamp: _stamp,
      body: _body,
    );
    expect(opened, isNotNull);
    expect(opened!.table, 'tasks');
    expect(opened.primaryKey, <Object?>['t1']);
    expect(opened.data, _task);
    expect(opened.textHash, _textHash);
  });

  test(
    'a changed byte, stamp, epoch, user or name does not open a row',
    () async {
      final keys = await OnlineKeys.fromDataKey(_dataKey);
      final raw = tryB64url(_body)!;
      final changed = List<int>.of(raw);
      changed[raw.length - 2] ^= 1;

      Future<OpenedRow?> open({
        String body = _body,
        int stamp = _stamp,
        int epoch = _epoch,
        String userId = _user,
        String k = _k,
      }) => openRow(
        keys: keys,
        userId: userId,
        epoch: epoch,
        k: k,
        stamp: stamp,
        body: body,
      );

      expect(await open(body: b64url(changed)), isNull);
      expect(await open(stamp: _stamp + 1), isNull);
      expect(await open(epoch: _epoch + 1), isNull);
      expect(await open(userId: 'u-9999'), isNull);
      final otherName = await rowName(
        keys: keys,
        table: 'tasks',
        primaryKey: <Object?>['t2'],
      );
      expect(await open(k: otherName), isNull);

      // A valid body whose table and key do not give its k is skipped too.
      final wrongName = await sealRow(
        keys: keys,
        userId: _user,
        epoch: _epoch,
        table: 'habits',
        primaryKey: <Object?>['h1'],
        data: <String, Object?>{'id': 'h1'},
        stamp: _stamp,
        nonce: _rowNonce,
      );
      expect(await open(body: wrongName.body, k: _k), isNull);
    },
  );

  test('KDF rounds and algorithm are checked', () {
    Map<String, Object?> info({
      int rounds = 1000000,
      String alg = 'pbkdf2-sha256',
    }) => <String, Object?>{
      'v': 1,
      'alg': alg,
      'rounds': rounds,
      'salt': b64url(_salt),
    };

    expect(KdfInfo.parse(info()).rounds, 1000000);
    expect(KdfInfo.parse(info(rounds: 600000)).rounds, 600000);
    expect(KdfInfo.parse(info(rounds: 10000000)).rounds, 10000000);
    for (final bad in <Map<String, Object?>>[
      info(rounds: 599999),
      info(rounds: 10000001),
      info(rounds: 0),
      info(alg: 'argon2'),
      <String, Object?>{
        'v': 2,
        'alg': 'pbkdf2-sha256',
        'rounds': 1000000,
        'salt': b64url(_salt),
      },
      <String, Object?>{
        'v': 1,
        'alg': 'pbkdf2-sha256',
        'rounds': 1000000,
        'salt': b64url(<int>[1, 2, 3]),
      },
    ]) {
      expect(() => KdfInfo.parse(bad), throwsA(isA<OnlineKeyException>()));
    }
  });

  test('nonces are random and never repeat in 10,000 rows', () async {
    final keys = await OnlineKeys.fromDataKey(_dataKey);
    final seen = <String>{};
    for (var i = 0; i < 10000; i++) {
      final sealed = await sealRow(
        keys: keys,
        userId: _user,
        epoch: _epoch,
        table: 'tasks',
        primaryKey: <Object?>['t$i'],
        data: <String, Object?>{'id': 't$i'},
        stamp: _stamp + i,
      );
      final raw = tryB64url(sealed.body)!;
      final nonce = base64Url.encode(raw.sublist(0, 12));
      expect(seen.add(nonce), isTrue, reason: 'nonce repeated at $i');
    }
    final zeros = List<int>.filled(12, 0);
    for (var i = 0; i < 100; i++) {
      expect(secureNonce(12), isNot(zeros));
    }
  });

  test('errors and keys never carry a key, passphrase or row text', () async {
    final keys = await OnlineKeys.fromDataKey(_dataKey);
    final strings = <String>[
      OnlineKeyException('badKdf').toString(),
      const OnlineException(OnlineProblem.wrongPassphrase).toString(),
      keys.toString(),
    ];
    for (final text in strings) {
      expect(text.contains('Aurora copy passphrase'), isFalse);
      expect(text.contains(_passphrase.trim()), isFalse);
      expect(text.contains('Buy milk'), isFalse);
      expect(text.contains(_kekHex), isFalse);
      expect(text.contains(_k), isFalse);
    }
    final sealed = hashText('Buy milk');
    expect(sealed.contains('Buy milk'), isFalse);
  });
}
