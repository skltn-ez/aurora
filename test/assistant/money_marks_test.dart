import 'dart:convert';

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/cards.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;
  late Rig rig;

  setUp(() {
    env = Env(now: DateTime.utc(2026, 12, 24, 10));
    rig = Rig(env);
  });

  tearDown(() => env.close());

  String marked(UserEntry user, MarkKind kind) {
    final TextMark mark = user.marks.singleWhere(
      (TextMark m) => m.kind == kind,
    );
    return user.text.substring(mark.start, mark.end);
  }

  test('a spending amount is money, not the peach amount mark', () async {
    await rig.engine.send('spent Rs 1,450 on lunch');
    final UserEntry user = (await rig.chat()).whereType<UserEntry>().single;
    expect(marked(user, MarkKind.money), 'Rs 1,450');
    expect(
      user.marks.where((TextMark m) => m.kind == MarkKind.amount),
      isEmpty,
    );
  });

  test('an income amount is money too', () async {
    await rig.engine.send('got paid Rs 5,000 today');
    final UserEntry user = (await rig.chat()).whereType<UserEntry>().single;
    expect(marked(user, MarkKind.money), 'Rs 5,000');
  });

  test('a counted habit keeps its amount peach', () async {
    await rig.engine.send('drank 2 glasses of water');
    final UserEntry user = (await rig.chat()).whereType<UserEntry>().single;
    expect(marked(user, MarkKind.amount), '2 glasses');
    expect(user.marks.where((TextMark m) => m.kind == MarkKind.money), isEmpty);
  });

  test('a time keeps its time mark', () async {
    await rig.engine.send('remind me in 20 min to stretch');
    final UserEntry user = (await rig.chat()).whereType<UserEntry>().single;
    expect(marked(user, MarkKind.time), contains('20'));
    expect(user.marks.where((TextMark m) => m.kind == MarkKind.money), isEmpty);
  });

  test('old saved amount marks and new money marks both read back', () {
    final ChatMessage old = ChatMessage(
      id: 'old',
      seq: 1,
      atUtc: '2026-12-24T10:00:00.000Z',
      who: 'me',
      body: 'spent 450',
      payload: jsonEncode(
        marksPayload(const <TextMark>[TextMark(6, 9, MarkKind.amount)]),
      ),
    );
    final ChatMessage fresh = ChatMessage(
      id: 'new',
      seq: 2,
      atUtc: '2026-12-24T10:01:00.000Z',
      who: 'me',
      body: 'spent 450',
      payload: jsonEncode(
        marksPayload(const <TextMark>[TextMark(6, 9, MarkKind.money)]),
      ),
    );
    final List<ChatEntry> entries = entriesFrom(<ChatMessage>[
      old,
      fresh,
    ], canUndo: (_) => false);
    final List<UserEntry> users = entries.whereType<UserEntry>().toList();
    expect(users, hasLength(2));
    expect(users.first.marks.single.kind, MarkKind.amount);
    expect(users.last.marks.single.kind, MarkKind.money);
  });
}
