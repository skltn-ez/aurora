import 'package:aurora/agent/local/local_agent.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _now = DateTime.utc(2026, 12, 23, 14);

LocalAgentResult _parse(String text) => LocalAgent.parse(text, _now);

ListItems _list(String text) => _parse(text) as ListItems;

void main() {
  group('list requests', () {
    final List<(String, ListKind, String)> cases = <(String, ListKind, String)>[
      ('list the tasks for today', ListKind.tasks, '2026-12-23'),
      ('show my tasks', ListKind.tasks, '2026-12-23'),
      ('what are my tasks tomorrow', ListKind.tasks, '2026-12-24'),
      ('what are my tasks yesterday', ListKind.tasks, '2026-12-22'),
      ('list my tasks for friday', ListKind.tasks, '2026-12-25'),
      ('what do I have today', ListKind.day, '2026-12-23'),
      ("what's on today", ListKind.day, '2026-12-23'),
      ('show my events tomorrow', ListKind.events, '2026-12-24'),
      ('my habits today', ListKind.habits, '2026-12-23'),
      ('which habits are left', ListKind.habits, '2026-12-23'),
      ('what did I eat today', ListKind.meals, '2026-12-23'),
      ('list my meals yesterday', ListKind.meals, '2026-12-22'),
      ('what did I spend today', ListKind.spending, '2026-12-23'),
    ];
    for (final (String text, ListKind kind, String day) in cases) {
      test('"$text" is a ${kind.name} list for $day', () {
        final ListItems result = _list(text);
        expect(result.kind, kind);
        expect(result.day, day);
      });
    }

    test('spending this week is Monday through Sunday', () {
      final ListItems result = _list('show my spending this week');
      expect(result.kind, ListKind.spending);
      expect(result.day, '2026-12-21');
      expect(result.endDay, '2026-12-27');
    });

    test('spending this month is the first through the last day', () {
      final ListItems result = _list('what did I spend this month');
      expect(result.kind, ListKind.spending);
      expect(result.day, '2026-12-01');
      expect(result.endDay, '2026-12-31');
    });

    test('tasks for a weekday use the next one', () {
      expect(_list('list the tasks for wednesday').day, '2026-12-23');
      expect(_list('list the tasks for thursday').day, '2026-12-24');
    });
  });

  test('food and money on a weekday mean the last one', () {
    expect(_list('what did I spend on friday').day, '2026-12-18');
    expect(_list('what did I eat on wednesday').day, '2026-12-23');
    expect(_list('what did I eat on tuesday').day, '2026-12-22');
  });

  group('whole messages only', () {
    const List<String> notLists = <String>[
      'add milk to my shopping list',
      'remind me to list the tasks',
      'make a list of ideas',
      "what's next",
      'what should I do today',
      'how much food is left',
      'how much budget is left',
      'how much did I spend today',
      'how was my week',
      'what did I eat today for lunch',
      'what do I spend 100 on',
    ];
    for (final String text in notLists) {
      test('"$text" stays as it is', () {
        expect(_parse(text), isNot(isA<ListItems>()), reason: text);
      });
    }
  });
}
