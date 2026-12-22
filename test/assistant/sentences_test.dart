import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

typedef Expect = void Function(List<ChatEntry> fresh);

/// The entries that a send added.
List<ChatEntry> _fresh(List<ChatEntry> all, int before) => all.sublist(before);

void _card(
  List<ChatEntry> fresh,
  CardKind kind,
  CardState state, {
  String? title,
}) {
  final cards = cardsOf(fresh);
  expect(cards, isNotEmpty, reason: 'expected a card in $fresh');
  expect(cards.last.kind, kind);
  expect(cards.last.state, state);
  if (title != null) expect(cards.last.title, title);
}

void _text(List<ChatEntry> fresh, {String? has, TextAction? action}) {
  final texts = fresh.whereType<TextEntry>().toList();
  expect(texts, isNotEmpty, reason: 'expected a plain answer in $fresh');
  if (has != null) {
    expect(texts.last.text, contains(has));
  }
  if (action != null) expect(texts.last.action, action);
}

void main() {
  late Env env;
  late Rig rig;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    rig = Rig(env);
  });

  tearDown(() => env.close());

  test('thirty real sentences, from send to card or row', () async {
    // Setup the sentences need: a habit to log and a fact to forget.
    await env.habits.createHabit(name: 'Stretch', kind: 'check');
    await env.tasks.createTask(
      title: 'call mum',
      day: '2025-12-22',
      timeMinutes: 1080,
    );
    await env.tasks.createTask(title: 'buy bread', day: '2025-12-22');

    final steps = <(String, Expect)>[
      (
        'remind me to call sam at 3 pm tomorrow',
        (f) {
          _card(f, CardKind.task, CardState.added, title: 'call sam');
        },
      ),
      (
        'remind me to pay the bill on friday',
        (f) {
          _card(f, CardKind.task, CardState.added);
        },
      ),
      (
        'every day drink water',
        (f) {
          _card(f, CardKind.habit, CardState.added, title: 'Drink water');
        },
      ),
      (
        'log stretch',
        (f) {
          _card(f, CardKind.habit, CardState.added);
        },
      ),
      (
        'I had rice and dal',
        (f) {
          _card(f, CardKind.meal, CardState.added);
        },
      ),
      (
        'I had a bowl of stew',
        (f) {
          _text(f, action: TextAction.openCamera);
        },
      ),
      (
        'spent 450 on lunch',
        (f) {
          _card(f, CardKind.money, CardState.added);
        },
      ),
      (
        'spent 1200 on groceries',
        (f) {
          _card(f, CardKind.money, CardState.added);
        },
      ),
      (
        'received 5000 salary',
        (f) {
          _card(f, CardKind.money, CardState.added);
        },
      ),
      (
        'remember that I like tea',
        (f) {
          _card(f, CardKind.memory, CardState.added);
        },
      ),
      (
        'forget tea',
        (f) {
          _card(f, CardKind.memory, CardState.added);
        },
      ),
      (
        'my pin is 4821',
        (f) {
          _text(f, has: "don't keep PINs");
        },
      ),
      (
        'what do you know about me',
        (f) {
          _text(f);
        },
      ),
      (
        'what is next',
        (f) {
          _text(f, has: 'Next');
        },
      ),
      (
        'how much food is left',
        (f) {
          _text(f, has: 'kcal');
        },
      ),
      (
        'how is my budget',
        (f) {
          _text(f);
        },
      ),
      (
        'how was my week',
        (f) {
          _text(f, has: 'Last 7 days');
        },
      ),
      (
        'thanks',
        (f) {
          _text(f, has: "You're welcome");
        },
      ),
      (
        'hello',
        (f) {
          _text(f, has: 'Hi.');
        },
      ),
      (
        'what can you do',
        (f) {
          _text(f, has: 'I can add tasks');
        },
      ),
      (
        'undo',
        (f) {
          _text(f, has: 'Undone');
        },
      ),
      (
        'finish buy bread',
        (f) {
          _card(f, CardKind.change, CardState.added);
        },
      ),
      (
        'delete the call mum task',
        (f) {
          _card(f, CardKind.change, CardState.asking);
        },
      ),
      (
        'tell me a joke about cats',
        (f) {
          _text(f, has: 'Try');
        },
      ),
      (
        'spent 300 on something',
        (f) {
          _card(f, CardKind.money, CardState.added);
        },
      ),
      (
        'had two eggs',
        (f) {
          _card(f, CardKind.meal, CardState.added);
        },
      ),
      (
        'remind me to water the plants at 7 am',
        (f) {
          _card(f, CardKind.task, CardState.added);
        },
      ),
      (
        'what is on today',
        (f) {
          _text(f, has: 'Today');
        },
      ),
      (
        'remind me to send the report at 9 am',
        (f) {
          _card(f, CardKind.task, CardState.added);
        },
      ),
      (
        'how much budget is left this month',
        (f) {
          _text(f);
        },
      ),
    ];
    expect(steps, hasLength(30));

    for (final (sentence, check) in steps) {
      final before = (await rig.engine.watchChat().first).length;
      await rig.engine.send(sentence);
      final all = await rig.engine.watchChat().first;
      try {
        check(_fresh(all, before));
      } catch (e) {
        fail('"$sentence" -> $e');
      }
      final rows = await rig.rows();
      expect(
        rows
            .where((ChatMessage r) => r.who == 'me')
            .map((ChatMessage r) => r.body),
        contains(
          sentence.startsWith('my pin') ? 'Private text, not saved' : sentence,
        ),
      );
    }
  });
}
