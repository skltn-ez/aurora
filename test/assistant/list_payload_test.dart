import 'dart:convert';

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/cards.dart';
import 'package:aurora/assistant/chat_store.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import '../data/helpers.dart';

ChatMessage _row(String id, String? payload) => ChatMessage(
  id: id,
  seq: 1,
  atUtc: '2026-12-23T09:00:00Z',
  who: 'text',
  body: 'A plain answer',
  kind: null,
  payload: payload,
);

void main() {
  final TalkList sample = TalkList(
    heading: 'Today, 1 task',
    kind: TalkListKind.tasks,
    day: '2026-12-23',
    rows: const <TalkListRow>[
      TalkListRow(
        type: TalkListRowType.task,
        id: 't1',
        title: 'Take a shower',
        minutes: 14 * 60,
        right: '2:00 pm',
        done: false,
      ),
    ],
  );

  test('payload round trip keeps the heading, kind, day and rows', () {
    final Object? decoded = jsonDecode(jsonEncode(sample.toJson()));
    final TalkList? back = TalkList.fromJson(decoded);
    expect(back, isNotNull);
    expect(back!.heading, sample.heading);
    expect(back.kind, sample.kind);
    expect(back.day, sample.day);
    expect(back.rows, hasLength(1));
    expect(back.rows.single.type, TalkListRowType.task);
    expect(back.rows.single.id, 't1');
    expect(back.rows.single.title, 'Take a shower');
    expect(back.rows.single.minutes, 840);
    expect(back.rows.single.right, '2:00 pm');
    expect(back.rows.single.done, isFalse);
  });

  test('a list with no rows round trips too', () {
    final TalkList empty = TalkList(
      heading: 'Today, 0 tasks',
      kind: TalkListKind.tasks,
      day: '2026-12-23',
      rows: const <TalkListRow>[],
    );
    expect(TalkList.fromJson(empty.toJson())!.rows, isEmpty);
  });

  test('broken list payloads become null so the words show instead', () {
    expect(TalkList.fromJson(null), isNull);
    expect(TalkList.fromJson(<String, Object?>{}), isNull);
    expect(
      TalkList.fromJson(<String, Object?>{...sample.toJson(), 'kind': 'x'}),
      isNull,
    );
    expect(
      TalkList.fromJson(<String, Object?>{...sample.toJson(), 'day': 'bad'}),
      isNull,
    );
    expect(
      TalkList.fromJson(<String, Object?>{...sample.toJson(), 'rows': 'x'}),
      isNull,
    );
    expect(
      TalkList.fromJson(<String, Object?>{
        ...sample.toJson(),
        'rows': <Object?>[
          for (var i = 0; i <= maxTalkListRows; i++)
            sample.rows.single.toJson(),
        ],
      }),
      isNull,
    );
    expect(
      TalkList.fromJson(<String, Object?>{
        ...sample.toJson(),
        'rows': <Object?>[
          <String, Object?>{
            'type': 'task',
            'id': 't1',
            'title': 'A',
            'minutes': 2000,
            'right': null,
            'done': false,
          },
        ],
      }),
      isNull,
    );
  });

  test('old rows without a list and broken payloads show as text', () {
    final List<ChatEntry> old = entriesFrom(<ChatMessage>[
      _row('o', jsonEncode(<String, Object?>{'v': 1})),
    ], canUndo: (_) => false);
    expect((old.single as TextEntry).text, 'A plain answer');
    expect((old.single as TextEntry).list, isNull);

    final List<ChatEntry> broken = entriesFrom(<ChatMessage>[
      _row(
        'b',
        jsonEncode(<String, Object?>{
          'v': 1,
          'list': <String, Object?>{'heading': 12},
        }),
      ),
    ], canUndo: (_) => false);
    expect((broken.single as TextEntry).text, 'A plain answer');
    expect((broken.single as TextEntry).list, isNull);
  });

  test(
    'ChatStore writes the list beside the words and reads it back',
    () async {
      final Env env = Env(now: DateTime.utc(2026, 12, 23, 9));
      addTearDown(env.close);
      final ChatStore store = ChatStore(env.db, env.chat);
      final String id = await store.addText(
        'Today you have 1 task: Take a shower at 2:00 pm.',
        null,
        list: sample,
      );
      final List<ChatEntry> entries = entriesFrom(
        await env.db.select(env.db.chatMessages).get(),
        canUndo: (_) => false,
      );
      final TextEntry entry = entries.single as TextEntry;
      expect(entry.id, id);
      expect(entry.text, contains('Take a shower'));
      expect(entry.list!.heading, 'Today, 1 task');
      expect(entry.list!.rows.single.title, 'Take a shower');
    },
  );
}
