import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/answers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../data/helpers.dart';

void main() {
  late Env env;
  late Answers answers;

  setUp(() {
    env = Env(now: DateTime.utc(2026, 12, 23, 14));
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

  test('normal afternoon lists the next day in time order', () async {
    await env.tasks.createTask(
      title: 'Call the bank',
      day: '2026-12-24',
      timeMinutes: 11 * 60,
    );
    await env.tasks.createTask(title: 'Buy milk', day: '2026-12-24');
    await env.calendar.upsertEvent(
      title: 'Dentist',
      day: '2026-12-24',
      startMinutes: 14 * 60,
      endMinutes: 15 * 60,
      source: 'phone',
    );

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Tomorrow, Thursday 24 December: Call the bank at 11:00 am, '
      'Dentist at 2:00 pm and Buy milk.',
    );
  });

  test('00:50 answers today and tomorrow on separate lines', () async {
    env.clock.now = DateTime.utc(2026, 12, 23, 0, 50);
    await env.tasks.createTask(
      title: 'Morning stretch',
      day: '2026-12-23',
      timeMinutes: 9 * 60,
    );
    await env.tasks.createTask(
      title: 'Call the bank',
      day: '2026-12-24',
      timeMinutes: 11 * 60,
    );

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Today, Wednesday 23 December: Morning stretch at 9:00 am.\n'
      'Tomorrow, Thursday 24 December: Call the bank at 11:00 am.',
    );
  });

  test('03:59 is still the early window', () async {
    env.clock.now = DateTime.utc(2026, 12, 23, 3, 59);
    await env.tasks.createTask(
      title: 'Early walk',
      day: '2026-12-23',
      timeMinutes: 6 * 60,
    );
    await env.tasks.createTask(
      title: 'Call the bank',
      day: '2026-12-24',
      timeMinutes: 11 * 60,
    );

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Today, Wednesday 23 December: Early walk at 6:00 am.\n'
      'Tomorrow, Thursday 24 December: Call the bank at 11:00 am.',
    );
  });

  test('04:00 answers only tomorrow', () async {
    env.clock.now = DateTime.utc(2026, 12, 23, 4);
    await env.tasks.createTask(
      title: 'Morning stretch',
      day: '2026-12-23',
      timeMinutes: 9 * 60,
    );
    await env.tasks.createTask(
      title: 'Call the bank',
      day: '2026-12-24',
      timeMinutes: 11 * 60,
    );

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Tomorrow, Thursday 24 December: Call the bank at 11:00 am.',
    );
  });

  test('end of month rolls into the next month', () async {
    env.clock.now = DateTime.utc(2026, 1, 31, 14);
    await env.tasks.createTask(
      title: 'Return library books',
      day: '2026-02-01',
      timeMinutes: 9 * 60,
    );

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Tomorrow, Sunday 1 February: Return library books at 9:00 am.',
    );
  });

  test('end of year rolls into the next year', () async {
    env.clock.now = DateTime.utc(2026, 12, 31, 14);
    await env.tasks.createTask(
      title: 'Plan the year',
      day: '2027-01-01',
      timeMinutes: 10 * 60,
    );

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Tomorrow, Friday 1 January: Plan the year at 10:00 am.',
    );
  });

  test('a repeating task is listed on tomorrow', () async {
    await env.tasks.createTask(
      title: 'Water the fern',
      day: '2026-12-20',
      timeMinutes: 8 * 60,
      repeat: 'day',
    );

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Tomorrow, Thursday 24 December: Water the fern at 8:00 am.',
    );
  });

  test('a finished task is not listed', () async {
    final done = await env.tasks.createTask(
      title: 'Old chore',
      day: '2026-12-24',
      timeMinutes: 7 * 60,
    );
    await env.tasks.setDone(done.id, '2026-12-24', true);
    await env.tasks.createTask(
      title: 'Pack the bag',
      day: '2026-12-24',
      timeMinutes: 10 * 60,
    );

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Tomorrow, Thursday 24 December: Pack the bag at 10:00 am.',
    );
  });

  test('an all-day event goes after timed items', () async {
    await env.calendar.upsertEvent(
      title: 'Fern festival',
      day: '2026-12-24',
      allDay: true,
      source: 'phone',
    );
    await env.tasks.createTask(
      title: 'Post the parcel',
      day: '2026-12-24',
      timeMinutes: 11 * 60,
    );

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Tomorrow, Thursday 24 December: Post the parcel at 11:00 am '
      'and Fern festival.',
    );
  });

  test('a duplicated event is listed once', () async {
    for (final source in ['one', 'two', 'three']) {
      await env.calendar.upsertEvent(
        title: 'Book club',
        day: '2026-12-24',
        startMinutes: 10 * 60,
        endMinutes: 11 * 60,
        source: source,
        externalId: 'book-$source',
      );
    }

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Tomorrow, Thursday 24 December: Book club at 10:00 am.',
    );
  });

  test('more than six items ends with and how many more', () async {
    const titles = <String>[
      'Check boiler',
      'Dust shelf',
      'Email ward',
      'Fold towels',
      'Grind spices',
      'Hang mirror',
      'Iron shirts',
      'Juice lemons',
      'Knit scarf',
    ];
    for (var i = 0; i < titles.length; i++) {
      await env.tasks.createTask(
        title: titles[i],
        day: '2026-12-24',
        timeMinutes: (8 + i) * 60,
      );
    }

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Tomorrow, Thursday 24 December: Check boiler at 8:00 am, '
      'Dust shelf at 9:00 am, Email ward at 10:00 am, '
      'Fold towels at 11:00 am, Grind spices at 12:00 pm, '
      'Hang mirror at 1:00 pm and 3 more.',
    );
  });

  test('nothing planned says so', () async {
    await env.tasks.createTask(title: 'Today only', day: '2026-12-23');

    expect(
      await answers.answer(QuestionKind.tomorrow),
      'Nothing is planned for tomorrow, Thursday 24 December.',
    );
  });
}
