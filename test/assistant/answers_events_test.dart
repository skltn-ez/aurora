import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/answers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../data/helpers.dart';

/// One copy of the same event in calendar [source].
Future<void> _copy(Env env, String source, {String title = 'Study group'}) =>
    env.calendar.upsertEvent(
      title: title,
      day: '2025-12-22',
      startMinutes: 10 * 60,
      endMinutes: 11 * 60,
      source: source,
      externalId: 'x-$source-$title',
    );

void main() {
  late Env env;
  late Answers answers;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    answers = Answers(
      db: env.db,
      ctx: env.ctx,
      tasks: env.tasks,
      food: env.food,
      money: env.money,
      calendar: env.calendar,
      settings: env.settings,
    );
  });

  tearDown(() => env.close());

  test('seven copies of one event count as one event', () async {
    for (var i = 1; i <= 7; i++) {
      await _copy(env, '$i');
    }
    expect(await answers.answer(QuestionKind.today), 'Today: 1 event.');
    expect(
      await answers.answer(QuestionKind.whatsNext),
      'Next: Study group at 10:00 am.',
    );
  });

  test('two different events count as two', () async {
    await _copy(env, '1');
    await _copy(env, '2', title: 'Dentist');
    expect(await answers.answer(QuestionKind.today), 'Today: 2 events.');
  });

  test('an event that has ended is not the next one', () async {
    await env.calendar.upsertEvent(
      title: 'Earlier',
      day: '2025-12-22',
      startMinutes: 7 * 60,
      endMinutes: 8 * 60,
      source: '1',
    );
    expect(
      await answers.answer(QuestionKind.whatsNext),
      isNot(contains('Earlier')),
    );
  });
}
