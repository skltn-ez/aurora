import 'dart:convert';

import 'package:aurora/agent/local/src/models.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:flutter_test/flutter_test.dart';

import '../remote/support.dart';

/// One valid text-request answer, for wrapper-damage cases.
final String _oneTask = _answer(<Object?>[_act()]);

String _answer(List<Object?> actions, {String answer = 'Done.'}) =>
    jsonEncode(<String, Object?>{'answer': answer, 'actions': actions});

/// A complete valid action with [change] applied on top.
Map<String, Object?> _act([
  Map<String, Object?> change = const <String, Object?>{},
]) => <String, Object?>{...actionBody(), ...change};

AiUnderstanding _parse(String text) =>
    parseUnderstanding(text, today: kToday, currency: 'Rs');

void _expectBad(String answer) {
  expect(
    () => _parse(answer),
    throwsA(
      isA<AiError>().having(
        (AiError e) => e.kind,
        'kind',
        AiErrorKind.badResponse,
      ),
    ),
    reason: answer.length > 60 ? '${answer.substring(0, 60)}…' : answer,
  );
}

/// A food-photo answer with [change] applied on top of a valid one.
String _foodPhoto([Map<String, Object?> change = const <String, Object?>{}]) =>
    jsonEncode(<String, Object?>{
      'kind': 'food',
      'meal_type': 'lunch',
      'portion': 'One plate',
      'confidence': 0.7,
      'note': '',
      'items': <Object?>[
        <String, Object?>{
          'name': 'Rice',
          'quantity': 1,
          'kcal': 300,
          'protein': 6,
          'carbs': 60,
          'fat': 1,
        },
      ],
      ...change,
    });

/// A receipt-photo answer with [change] applied on top of a valid one.
String _receipt([Map<String, Object?> change = const <String, Object?>{}]) =>
    jsonEncode(<String, Object?>{
      'kind': 'receipt',
      'total': 12.5,
      'currency': 'Rs',
      'day': '2026-12-21',
      'category': 'Groceries',
      'merchant': 'Shop',
      'note': '',
      ...change,
    });

void _expectPhotoBad(String text) {
  expect(
    () => parseFoodPhoto(text),
    throwsA(isA<AiError>()),
    reason: 'food: $text',
  );
}

void _expectReceiptBad(String text) {
  expect(
    () => parseReceiptPhoto(text, today: kToday, currency: 'Rs'),
    throwsA(isA<AiError>()),
    reason: 'receipt: $text',
  );
}

/// [ok] is null when the answer must be rejected as a bad response; otherwise
/// it checks the parsed understanding.
typedef _Case = ({
  String name,
  String answer,
  void Function(AiUnderstanding)? ok,
});

void main() {
  final List<_Case> cases = <_Case>[
    // -- Fields an action does not use are never read, so an odd value in
    // one of them must not cost the user the whole answer. ----
    for (final MapEntry<String, Object?> odd in <String, Object?>{
      'repeat': '',
      'repeat_days': 'none',
      'habit_kind': '',
      'meal_type': '',
      'fact_topic': '',
      'currency': 'coins',
      'goal': -1,
      'items': 'none',
      'day': 'soon',
      'time': '99:99',
      'group': 'A group name that is much longer than twenty letters',
    }.entries)
      (
        name: 'a habit tick with an odd unused ${odd.key}',
        answer: _answer(<Object?>[
          <String, Object?>{
            ...actionBody(action: 'log_habit', habit: 'Water'),
            'amount': 1,
            odd.key: odd.value,
          },
        ]),
        ok: (AiUnderstanding u) {
          final LogHabit log = u.result! as LogHabit;
          expect(log.habit, 'Water');
          expect(log.amount, 1);
        },
      ),
    (
      name: 'words with an empty list of actions',
      answer: _answer(<Object?>[], answer: 'Which one do you mean?'),
      ok: (AiUnderstanding u) {
        expect(u.result, isNull);
        expect(u.text, 'Which one do you mean?');
      },
    ),
    // -- The wrapper itself is damaged: nothing inside can be trusted. ----
    (name: 'empty answer', answer: '', ok: null),
    (name: 'whitespace only', answer: '  \n\t ', ok: null),
    (
      name: 'text before the JSON',
      answer: 'Sure, here you go:\n$_oneTask',
      ok: null,
    ),
    (
      name: 'text after the JSON',
      answer: '$_oneTask\nHope that helps!',
      ok: null,
    ),
    (
      name: 'code fence around the JSON',
      answer: '```json\n$_oneTask\n```',
      ok: null,
    ),
    (name: 'two JSON objects', answer: '$_oneTask\n$_oneTask', ok: null),
    (
      name: 'cut-off JSON',
      answer: _oneTask.substring(0, _oneTask.length - 12),
      ok: null,
    ),
    (
      name: 'trailing comma',
      answer: '${_oneTask.substring(0, _oneTask.length - 1)},}',
      ok: null,
    ),
    (name: 'a list instead of an object', answer: '["add_task"]', ok: null),
    (
      name: 'HTML error page',
      answer: '<html><body><h1>502 Bad Gateway</h1><p>nginx</p></body></html>',
      ok: null,
    ),
    (name: 'JSON null', answer: 'null', ok: null),
    (name: 'JSON number', answer: '42', ok: null),
    (name: 'JSON string', answer: '"add_task please"', ok: null),
    (name: 'missing actions', answer: '{"answer":"Done."}', ok: null),
    (
      name: 'missing answer',
      answer: jsonEncode(<String, Object?>{
        'actions': <Object?>[_act()],
      }),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddTask>()),
    ),
    (
      name: 'extra top-level key',
      answer: jsonEncode(<String, Object?>{
        'answer': 'Done.',
        'actions': <Object?>[_act()],
        'run': 'rm -rf',
      }),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddTask>()),
    ),
    (
      name: 'actions is a string',
      answer: '{"answer":"Done.","actions":"add_task"}',
      ok: null,
    ),
    (
      name: 'actions is an object',
      answer: '{"answer":"Done.","actions":{"action":"add_task"}}',
      ok: null,
    ),
    (
      name: 'empty actions list and no words',
      answer: '{"answer":"","actions":[]}',
      ok: null,
    ),
    (name: 'null action entry', answer: _answer(<Object?>[null]), ok: null),
    (
      name: 'string action entry',
      answer: _answer(<Object?>['add_task']),
      ok: null,
    ),
    (
      name: 'list action entry',
      answer: _answer(<Object?>[
        <Object?>[1, 2],
      ]),
      ok: null,
    ),
    (
      name: 'empty action object',
      answer: _answer(<Object?>[<String, Object?>{}]),
      ok: null,
    ),
    (
      name: 'answer is a number',
      answer: jsonEncode(<String, Object?>{
        'answer': 42,
        'actions': <Object?>[_act()],
      }),
      ok: null,
    ),
    (
      name: 'answer is a list',
      answer: jsonEncode(<String, Object?>{
        'answer': <Object?>['Done.'],
        'actions': <Object?>[_act()],
      }),
      ok: null,
    ),
    (
      name: 'overlong answer text',
      answer: jsonEncode(<String, Object?>{
        'answer': 'x' * 1001,
        'actions': <Object?>[_act()],
      }),
      ok: null,
    ),

    // -- The action name and its fields are damaged. -----------------------
    (
      name: 'unknown action',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'explode'}),
      ]),
      ok: null,
    ),
    (
      name: 'null action',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': null}),
      ]),
      ok: null,
    ),
    (
      name: 'numeric action',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 7}),
      ]),
      ok: null,
    ),
    (
      name: 'missing note key',
      answer: _answer(<Object?>[
        <String, Object?>{...actionBody()}..remove('note'),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddTask>()),
    ),
    (
      name: 'extra action key',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'run_shell': 'rm -rf'}),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddTask>()),
    ),
    (
      name: 'null title',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'title': null}),
      ]),
      ok: null,
    ),
    (
      name: 'empty title',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'title': ''}),
      ]),
      ok: null,
    ),
    (
      name: 'huge title',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'title': 'x' * 5000}),
      ]),
      ok: null,
    ),
    (
      name: 'control character in title',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'title': 'Badtitle'}),
      ]),
      ok: null,
    ),
    (
      name: 'title as list',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'title': <Object?>['Call Sam'],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'title as number',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'title': 7}),
      ]),
      ok: null,
    ),
    (
      name: 'title as bool',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'title': true}),
      ]),
      ok: null,
    ),

    // -- Dates and times. ---------------------------------------------------
    (
      name: 'day "tomorrow"',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': 'tomorrow'}),
      ]),
      ok: null,
    ),
    (
      name: 'day "next Friday"',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': 'next Friday'}),
      ]),
      ok: null,
    ),
    (
      name: 'impossible date',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': '2025-02-30'}),
      ]),
      ok: null,
    ),
    (
      name: 'month 13',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': '2026-13-01'}),
      ]),
      ok: null,
    ),
    (
      name: 'day-first date',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': '22/12/2026'}),
      ]),
      ok: null,
    ),
    (
      name: 'day yesterday for a new task',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': '2026-12-21'}),
      ]),
      ok: null,
    ),
    (
      name: 'day in 2010',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': '2010-01-01'}),
      ]),
      ok: null,
    ),
    (
      name: 'day in 2040',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': '2040-01-01'}),
      ]),
      ok: null,
    ),
    (
      name: 'padded day',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': ' 2026-12-23'}),
      ]),
      ok: null,
    ),
    (
      name: 'null day',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': null}),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddTask>()),
    ),
    (
      name: 'numeric day',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': 20261223}),
      ]),
      ok: null,
    ),
    (
      name: 'time 25:00',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'time': '25:00'}),
      ]),
      ok: null,
    ),
    (
      name: 'time with seconds',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'time': '13:00:00'}),
      ]),
      ok: null,
    ),
    (
      name: 'time "1 PM"',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'time': '1 PM'}),
      ]),
      ok: null,
    ),
    (
      name: 'time "3pm"',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'time': '3pm'}),
      ]),
      ok: null,
    ),
    (
      name: 'time "noon"',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'time': 'noon'}),
      ]),
      ok: null,
    ),
    (
      name: 'single-digit hour',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'time': '9:00'}),
      ]),
      ok: null,
    ),
    (
      name: 'null time',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'time': null}),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddTask>()),
    ),
    (
      name: 'numeric time',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'time': 930}),
      ]),
      ok: null,
    ),
    (
      name: 'lead minutes as text',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'lead_minutes': '10'}),
      ]),
      ok: null,
    ),
    (
      name: 'lead minutes fractional',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'lead_minutes': 1.5}),
      ]),
      ok: null,
    ),
    (
      name: 'lead minutes negative',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'lead_minutes': -5}),
      ]),
      ok: null,
    ),
    (
      name: 'lead minutes 5000',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'lead_minutes': 5000}),
      ]),
      ok: null,
    ),
    (
      name: 'repeat nonsense',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'repeat': 'sometimes'}),
      ]),
      ok: null,
    ),
    (
      name: 'repeat_days as text',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'repeat': 'weekly', 'repeat_days': '1'}),
      ]),
      ok: null,
    ),
    (
      name: 'repeat_days null',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'repeat_days': null}),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddTask>()),
    ),
    (
      name: 'repeat_days fractional',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'repeat': 'weekly',
          'repeat_days': <Object?>[1.5],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'repeat_days day 9',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'repeat': 'weekly',
          'repeat_days': <Object?>[9],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'repeat_days too many',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'repeat': 'weekly',
          'repeat_days': <Object?>[1, 2, 3, 4, 5, 6, 7, 1],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'weekly repeat with no days',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'repeat': 'weekly', 'repeat_days': <int>[]}),
      ]),
      ok: null,
    ),
    (
      name: 'weekly repeat with a null day',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'repeat': 'weekly',
          'repeat_days': <Object?>[null],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'bad habit_kind on a task',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'habit_kind': 'weird'}),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddTask>()),
    ),
    (
      name: 'bad meal_type',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'add_meal', 'meal_type': 'brunch'}),
      ]),
      ok: null,
    ),
    (
      name: 'bad fact_topic',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'remember_fact',
          'fact': 'I take the bus to work',
          'fact_topic': 'secrets',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'currency too short',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': 3,
          'currency': 'RU',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'lowercase currency',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': 3,
          'currency': 'usd',
          'title': '',
        }),
      ]),
      ok: null,
    ),

    // -- Numbers given as text, or out of range. -----------------------------
    (
      name: 'goal as text',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_habit',
          'habit': 'Water',
          'habit_kind': 'check',
          'goal': '8',
          'time': '08:00',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'counted habit with goal zero',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'count',
          goal: 0,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'habit goal negative',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: -3,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'habit goal huge',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 1e12,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'amount "1,450"',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': '1,450',
          'currency': 'Rs',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'amount "Rs 1450"',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': 'Rs 1450',
          'currency': 'Rs',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'amount "2k"',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': '2k',
          'currency': 'Rs',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'amount true',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': true,
          'currency': 'Rs',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'amount null',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': null,
          'currency': 'Rs',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'amount as list',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': <Object?>[12.5],
          'currency': 'Rs',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'spending zero',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': 0,
          'currency': 'Rs',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'spending negative',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': -5,
          'currency': 'Rs',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'spending 1e12',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': 1e12,
          'currency': 'Rs',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'spending NaN',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': 0,
          'currency': 'Rs',
          'title': '',
        }),
      ]).replaceFirst('"amount":0', '"amount":NaN'),
      ok: null,
    ),
    (
      name: 'spending Infinity',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': 0,
          'currency': 'Rs',
          'title': '',
        }),
      ]).replaceFirst('"amount":0', '"amount":Infinity'),
      ok: null,
    ),
    (
      name: 'income zero',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_income',
          'amount': 0,
          'currency': 'Rs',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'log habit zero means one tick',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'log_habit',
          'habit': 'Water',
          'amount': 0,
          'title': '',
        }),
      ]),
      ok: (AiUnderstanding u) {
        final LogHabit log = u.result! as LogHabit;
        expect(log.habit, 'Water');
        expect(log.amount, 1);
      },
    ),
    (
      name: 'log habit empty name',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'log_habit',
          'habit': '',
          'amount': 1,
          'title': '',
        }),
      ]),
      ok: null,
    ),

    // -- Habits: gap and end-minute damage. ----------------------------------
    (
      name: 'habit gap 5 minutes',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
          everyMinutes: 5,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'habit gap 14 minutes',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
          everyMinutes: 14,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'habit gap 721 minutes',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
          everyMinutes: 721,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'habit gap 1000 minutes',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
          everyMinutes: 1000,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'habit gap as text',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
          everyMinutes: 60,
        ),
      ]).replaceFirst('"every_minutes":60', '"every_minutes":"60"'),
      ok: null,
    ),
    (
      name: 'habit gap fractional',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
          everyMinutes: 60,
        ),
      ]).replaceFirst('"every_minutes":60', '"every_minutes":1.5'),
      ok: null,
    ),
    (
      name: 'habit gap null',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
        ),
      ]).replaceFirst('"every_minutes":0', '"every_minutes":null'),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddHabit>()),
    ),
    (
      name: 'habit end before its start',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '18:00',
          everyMinutes: 60,
          untilMinutes: 360,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'habit end equal to its start',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '18:00',
          everyMinutes: 60,
          untilMinutes: 1080,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'habit end before the default start',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '',
          everyMinutes: 60,
          untilMinutes: 300,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'habit end minute 1440',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
          everyMinutes: 60,
          untilMinutes: 1440,
        ),
      ]),
      ok: null,
    ),
    (
      name: 'habit until as text',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
          everyMinutes: 60,
          untilMinutes: 1320,
        ),
      ]).replaceFirst('"until_minutes":1320', '"until_minutes":"22:00"'),
      ok: null,
    ),

    // -- Commands about existing things. -------------------------------------
    (
      name: 'complete_task with no words',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'complete_task', 'title': ''}),
      ]),
      ok: null,
    ),
    (
      name: 'change_task that changes nothing',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'change_task',
          'task': 'gym',
          'title': '',
          'day': '',
          'time': '',
          'lead_minutes': 0,
        }),
      ]),
      ok: null,
    ),
    (
      name: 'change_task with no task name',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'change_task',
          'task': '',
          'time': '19:00',
          'lead_minutes': 0,
        }),
      ]),
      ok: null,
    ),
    (
      name: 'change_task with a bad day',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'change_task',
          'task': 'gym',
          'day': 'not-a-day',
          'lead_minutes': 0,
        }),
      ]),
      ok: null,
    ),
    (
      name: 'delete_task naming nothing',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'delete_task',
          'task': '',
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'delete_task with null name',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'delete_task',
          'task': null,
          'title': '',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'delete_last carrying a bad day',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'delete_last', 'day': 'garbage'}),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<DeleteLast>()),
    ),
    (
      name: 'undo_last carrying a bad time',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'undo_last', 'time': '99:99'}),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<UndoLast>()),
    ),
    (
      name: 'create_group with no name',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'create_group', 'group': ''}),
      ]),
      ok: null,
    ),
    (
      name: 'create_group name too long',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'create_group', 'group': 'x' * 21}),
      ]),
      ok: null,
    ),
    (
      name: 'forget_fact naming nothing',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'forget_fact', 'fact': ''}),
      ]),
      ok: null,
    ),
    (
      name: 'remember_fact too short',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'remember_fact',
          'fact': 'ok',
          'fact_topic': 'talk',
        }),
      ]),
      ok: null,
    ),
    (
      name: 'remember_fact too long',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'remember_fact',
          'fact': 'x' * 201,
          'fact_topic': 'talk',
        }),
      ]),
      ok: null,
    ),

    // -- Meals. ----------------------------------------------------------------
    (
      name: 'meal with no items',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'add_meal', 'items': <Object?>[]}),
      ]),
      ok: null,
    ),
    (
      name: 'meal items as text',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'add_meal', 'items': 'rice'}),
      ]),
      ok: null,
    ),
    (
      name: 'meal item missing a key',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Rice',
              'quantity': 1,
              'kcal': 300,
              'protein': 6,
              'carbs': 60,
            },
          ],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'meal item with an extra key',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Rice',
              'quantity': 1,
              'kcal': 300,
              'protein': 6,
              'carbs': 60,
              'fat': 1,
              'sauce': 'extra',
            },
          ],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'meal item empty name',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'items': <Object?>[
            <String, Object?>{
              'name': '',
              'quantity': 1,
              'kcal': 300,
              'protein': 6,
              'carbs': 60,
              'fat': 1,
            },
          ],
        }),
      ]),
      ok: null,
    ),
    (
      // An unknown amount means one serving; the rest of the answer is kept.
      name: 'meal item quantity zero is one serving',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Rice',
              'quantity': 0,
              'kcal': 300,
              'protein': 6,
              'carbs': 60,
              'fat': 1,
            },
          ],
        }),
      ]),
      ok: (AiUnderstanding u) {
        final MealItem rice = (u.result! as AddMeal).items.single;
        expect(rice.quantity, 1);
        expect(rice.kcal, 300);
      },
    ),
    (
      name: 'meal item quantity as text',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Rice',
              'quantity': '1',
              'kcal': 300,
              'protein': 6,
              'carbs': 60,
              'fat': 1,
            },
          ],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'meal kcal -5',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Soup',
              'quantity': 1,
              'kcal': -5,
              'protein': 6,
              'carbs': 60,
              'fat': 1,
            },
          ],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'meal kcal 100000',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Feast',
              'quantity': 1,
              'kcal': 100000,
              'protein': 6,
              'carbs': 60,
              'fat': 1,
            },
          ],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'meal protein 5000',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Steak',
              'quantity': 1,
              'kcal': 500,
              'protein': 5000,
              'carbs': 0,
              'fat': 30,
            },
          ],
        }),
      ]),
      ok: null,
    ),
    (
      name: 'meal with 21 items',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'items': List<Object?>.generate(
            21,
            (int i) => <String, Object?>{
              'name': 'Item $i',
              'quantity': 1,
              'kcal': 10,
              'protein': 1,
              'carbs': 1,
              'fat': 1,
            },
          ),
        }),
      ]),
      ok: null,
    ),

    // -- Repeats, duplicates and counts. ---------------------------------------
    (
      name: 'the same action twice',
      answer: _answer(<Object?>[_act(), _act()]),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddTask>()),
    ),
    (
      name: 'the same action twice, keys reordered',
      answer: _answer(<Object?>[
        _act(),
        <String, Object?>{
          for (final MapEntry<String, Object?> e
              in actionBody().entries.toList().reversed)
            e.key: e.value,
        },
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<AddTask>()),
    ),
    (
      name: 'one good and one damaged action',
      answer: _answer(<Object?>[
        _act(),
        _act(<String, Object?>{'day': '2026-02-30'}),
      ]),
      ok: null,
    ),
    (
      name: '9 actions',
      answer: _answer(
        List<Object?>.generate(
          9,
          (int i) => _act(<String, Object?>{'title': 'Task $i'}),
        ),
      ),
      ok: null,
    ),
    (
      name: '60 actions',
      answer: _answer(
        List<Object?>.generate(
          60,
          (int i) => _act(<String, Object?>{'title': 'Task $i'}),
        ),
      ),
      ok: null,
    ),

    // -- Answers that are odd but usable. -------------------------------------
    (
      name: 'a plain task',
      answer: _oneTask,
      ok: (AiUnderstanding u) {
        final AddTask t = u.result! as AddTask;
        expect(t.title, 'Call Sam');
        expect(t.day, DateTime(2026, 12, 23));
        expect(t.time, const LocalTime(15, 30));
        expect(t.leadMinutes, 10);
      },
    ),
    (
      name: 'a 24-hour time',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'time': '13:00'}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddTask).time, const LocalTime(13, 0));
      },
    ),
    (
      name: 'an empty day means today',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': ''}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddTask).day, kToday);
      },
    ),
    (
      name: 'a task for today',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'day': '2026-12-22'}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddTask).day, DateTime(2026, 12, 22));
      },
    ),
    (
      name: 'an emoji title',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'title': '🎉 Party 🎉'}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddTask).title, '🎉 Party 🎉');
      },
    ),
    (
      name: 'a Devanagari title',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'title': 'दूध लाना'}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddTask).title, 'दूध लाना');
      },
    ),
    (
      name: 'a title of exactly 200 letters',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'title': 'x' * 200}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddTask).title, 'x' * 200);
      },
    ),
    (
      name: 'a task into a group',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'group': 'Work'}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddTask).group, 'Work');
      },
    ),
    (
      name: 'a weekly repeat',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'repeat': 'weekly',
          'repeat_days': <Object?>[1, 3],
        }),
      ]),
      ok: (AiUnderstanding u) {
        final TaskRepeat r = (u.result! as AddTask).repeat;
        expect(r.type, RepeatType.weekly);
        expect(r.days, <int>{1, 3});
      },
    ),
    (
      name: 'a daily repeat',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'repeat': 'daily'}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddTask).repeat.type, RepeatType.daily);
      },
    ),
    (
      name: 'a habit with a valid gap and end',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          repeat: 'daily',
          time: '08:00',
          everyMinutes: 60,
          untilMinutes: 1320,
        ),
      ]),
      ok: (AiUnderstanding u) {
        final AddHabit h = u.result! as AddHabit;
        expect(h.everyMinutes, 60);
        expect(h.untilMinutes, 1320);
        expect(h.time, const LocalTime(8, 0));
      },
    ),
    (
      name: 'a habit gap of 15 minutes',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
          everyMinutes: 15,
        ),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddHabit).everyMinutes, 15);
      },
    ),
    (
      name: 'a habit gap of 720 minutes',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '08:00',
          everyMinutes: 720,
        ),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddHabit).everyMinutes, 720);
      },
    ),
    (
      name: 'a habit end with no start time',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Water',
          habitKind: 'check',
          goal: 8,
          time: '',
          everyMinutes: 60,
          untilMinutes: 1320,
        ),
      ]),
      ok: (AiUnderstanding u) {
        final AddHabit h = u.result! as AddHabit;
        expect(h.everyMinutes, 60);
        expect(h.untilMinutes, 1320);
        expect(h.time, isNull);
      },
    ),
    (
      name: 'a habit with no gap',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Gym',
          habitKind: 'check',
          goal: 1,
          repeat: 'daily',
          time: '18:00',
        ),
      ]),
      ok: (AiUnderstanding u) {
        final AddHabit h = u.result! as AddHabit;
        expect(h.everyMinutes, isNull);
        expect(h.untilMinutes, isNull);
      },
    ),
    (
      name: 'a habit end without a gap stays empty',
      answer: _answer(<Object?>[
        actionBody(
          action: 'add_habit',
          habit: 'Gym',
          habitKind: 'check',
          goal: 1,
          time: '18:00',
          everyMinutes: 0,
          untilMinutes: 1320,
        ),
      ]),
      ok: (AiUnderstanding u) {
        final AddHabit h = u.result! as AddHabit;
        expect(h.everyMinutes, isNull);
        expect(h.untilMinutes, isNull);
      },
    ),
    (
      name: 'logging a habit',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'log_habit',
          'habit': 'Water',
          'amount': 2,
          'title': '',
        }),
      ]),
      ok: (AiUnderstanding u) {
        final LogHabit l = u.result! as LogHabit;
        expect(l.habit, 'Water');
        expect(l.amount, 2);
      },
    ),
    (
      name: 'completing a task',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'complete_task', 'title': 'Call Sam'}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as CompleteTask).words, 'Call Sam');
      },
    ),
    (
      name: 'changing only the time',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'change_task',
          'task': 'gym',
          'title': '',
          'day': '',
          'time': '19:00',
          'lead_minutes': 0,
        }),
      ]),
      ok: (AiUnderstanding u) {
        final ChangeTask c = u.result! as ChangeTask;
        expect(c.words, 'gym');
        expect(c.time, const LocalTime(19, 0));
        expect(c.day, isNull);
        expect(c.title, isNull);
      },
    ),
    (
      name: 'moving a task into a group',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'change_task',
          'task': 'gym',
          'title': '',
          'day': '',
          'time': '',
          'lead_minutes': 0,
          'group': 'Health',
        }),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as ChangeTask).group, 'Health');
      },
    ),
    (
      name: 'deleting a named task',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'delete_task',
          'task': 'gym',
          'title': '',
        }),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as DeleteTask).words, 'gym');
      },
    ),
    (
      name: 'deleting "everything" names nothing concrete',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'delete_task',
          'task': 'everything',
          'title': '',
        }),
      ]),
      ok: (AiUnderstanding u) {
        // The words pass through; the app matches them against real tasks.
        expect((u.result! as DeleteTask).words, 'everything');
      },
    ),
    (
      name: 'delete_last',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'delete_last'}),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<DeleteLast>()),
    ),
    (
      name: 'undo_last',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'undo_last'}),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<UndoLast>()),
    ),
    (
      name: 'list_facts',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'list_facts'}),
      ]),
      ok: (AiUnderstanding u) => expect(u.result, isA<ListFacts>()),
    ),
    (
      name: 'create_group',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'create_group', 'group': 'Errands'}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as CreateGroup).name, 'Errands');
      },
    ),
    (
      name: 'spending in minor units',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': 12.5,
          'category': 'Food',
          'currency': 'Rs',
          'note': 'lunch',
          'title': '',
        }),
      ]),
      ok: (AiUnderstanding u) {
        final AddSpending s = u.result! as AddSpending;
        expect(s.amountMinorUnits, 1250);
        expect(s.currency, 'Rs');
      },
    ),
    (
      name: 'spending with empty currency falls back',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': 3,
          'currency': '',
          'title': '',
        }),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddSpending).currency, 'Rs');
      },
    ),
    (
      name: 'income',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_income',
          'amount': 100,
          'currency': 'USD',
          'title': '',
        }),
      ]),
      ok: (AiUnderstanding u) {
        final AddIncome i = u.result! as AddIncome;
        expect(i.amountMinorUnits, 10000);
        expect(i.currency, 'USD');
      },
    ),
    (
      name: 'a meal',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'meal_type': 'lunch',
          'title': '',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Rice',
              'quantity': 1,
              'kcal': 300,
              'protein': 6,
              'carbs': 60,
              'fat': 1,
            },
          ],
        }),
      ]),
      ok: (AiUnderstanding u) {
        final AddMeal m = u.result! as AddMeal;
        expect(m.mealType, MealType.lunch);
        expect(m.totalKcal, 300);
      },
    ),
    (
      name: 'a meal with unknown calories',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'add_meal',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Mystery stew',
              'quantity': 1,
              'kcal': -1,
              'protein': -1,
              'carbs': -1,
              'fat': -1,
            },
          ],
        }),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as AddMeal).hasUnknownItems, isTrue);
      },
    ),
    (
      name: 'remembering an ordinary fact',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'remember_fact',
          'fact': 'I take the bus to work',
          'fact_topic': 'routine',
        }),
      ]),
      ok: (AiUnderstanding u) {
        expect(u.result, isA<RememberFact>());
      },
    ),
    (
      name: 'remembering a password is refused',
      answer: _answer(<Object?>[
        _act(<String, Object?>{
          'action': 'remember_fact',
          'fact': 'my bank password is hunter2',
          'fact_topic': 'money',
        }),
      ]),
      ok: (AiUnderstanding u) {
        expect(u.result, isA<RefusedSecret>());
      },
    ),
    (
      name: 'forgetting a fact',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'forget_fact', 'fact': 'I like tea'}),
      ]),
      ok: (AiUnderstanding u) {
        expect((u.result! as ForgetFact).text, 'I like tea');
      },
    ),
    (
      name: 'a question action gives text only',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'question', 'title': ''}),
      ]),
      ok: (AiUnderstanding u) {
        expect(u.result, isNull);
        expect(u.hasQuestion, isTrue);
      },
    ),
    (
      name: 'a none action gives text only',
      answer: _answer(<Object?>[
        _act(<String, Object?>{'action': 'none', 'title': ''}),
      ]),
      ok: (AiUnderstanding u) {
        expect(u.result, isNull);
        expect(u.hasQuestion, isFalse);
      },
    ),
    (
      name: 'two different actions',
      answer: _answer(<Object?>[
        _act(),
        _act(<String, Object?>{
          'action': 'add_spending',
          'amount': 12.5,
          'category': 'Transport',
          'currency': 'Rs',
          'note': 'taxi',
          'title': '',
          'day': '',
          'time': '',
          'lead_minutes': 0,
        }),
      ]),
      ok: (AiUnderstanding u) {
        final Several s = u.result! as Several;
        expect(s.results, hasLength(2));
        expect(s.results[0], isA<AddTask>());
        expect(s.results[1], isA<AddSpending>());
      },
    ),
    (
      name: 'eight different actions is the most allowed',
      answer: _answer(
        List<Object?>.generate(
          8,
          (int i) => _act(<String, Object?>{'title': 'Task $i'}),
        ),
      ),
      ok: (AiUnderstanding u) {
        expect((u.result! as Several).results, hasLength(8));
      },
    ),
    (
      name: 'the answer text is kept',
      answer: _answer(<Object?>[_act()], answer: 'Added your task.'),
      ok: (AiUnderstanding u) => expect(u.text, 'Added your task.'),
    ),
  ];

  for (final _Case c in cases) {
    test(c.name, () {
      if (c.ok == null) {
        _expectBad(c.answer);
      } else {
        c.ok!(_parse(c.answer));
      }
    });
  }

  group('photo answers', () {
    test('a photo kind that is neither food nor not_food', () {
      _expectPhotoBad(_foodPhoto(<String, Object?>{'kind': 'picture'}));
    });

    test('confidence as text', () {
      _expectPhotoBad(_foodPhoto(<String, Object?>{'confidence': 'high'}));
    });

    test('confidence above 1', () {
      _expectPhotoBad(_foodPhoto(<String, Object?>{'confidence': 1.5}));
    });

    test('items that are not a list', () {
      _expectPhotoBad(_foodPhoto(<String, Object?>{'items': 'rice'}));
    });

    test('an item calorie value of 100000', () {
      _expectPhotoBad(
        _foodPhoto(<String, Object?>{
          'items': <Object?>[
            <String, Object?>{
              'name': 'Feast',
              'quantity': 1,
              'kcal': 100000,
              'protein': 1,
              'carbs': 1,
              'fat': 1,
            },
          ],
        }),
      );
    });

    test('a receipt total as text', () {
      _expectReceiptBad(_receipt(<String, Object?>{'total': '12.50'}));
    });

    test('a receipt day that is not a date', () {
      _expectReceiptBad(_receipt(<String, Object?>{'day': 'tomorrow'}));
    });

    test('a receipt currency that is not a code', () {
      _expectReceiptBad(_receipt(<String, Object?>{'currency': 'rupees'}));
    });

    test('a photo that is not a receipt', () {
      final PhotoReading reading = parseReceiptPhoto(
        _receipt(<String, Object?>{
          'kind': 'not_receipt',
          'note': 'This is a cat.',
        }),
        today: kToday,
        currency: 'Rs',
      );
      expect(reading, isA<PhotoUnrecognised>());
    });
  });

  test('a yes or no habit needs no goal', () {
    final String answer = _answer(<Object?>[
      actionBody(
        action: 'add_habit',
        habit: 'Water',
        habitKind: 'check',
        goal: 0,
      ),
    ]);
    expect(() => _parse(answer), returnsNormally);
  });
}
