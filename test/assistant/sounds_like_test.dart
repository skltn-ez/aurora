import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/sounds_like.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  group('soundAlike', () {
    const matching = <(String, String)>[
      ('interview', 'Pay Internet bill'),
      ('internet', 'Pay Internet bill'),
      ('reeding', 'Reading'),
      ('exersize', 'Exercise'),
      ('cykling', 'Cycling'),
      ('grosaries', 'Groceries'),
      ('dentest', 'Dentist'),
      ('meting', 'Meeting'),
      ('wader', 'Water'),
      ('electrik', 'Electric'),
      ('laundrey', 'Laundry'),
      ('homewrok', 'Homework'),
      ('diner', 'Dinner'),
      ('galery', 'Gallery'),
      ('mesage', 'Message'),
      ('rupert', 'Robert'),
      ('chaptor', 'Chapter'),
    ];

    const different = <(String, String)>[
      ('cat', 'car'),
      ('mum', 'mom'),
      ('gym', 'game'),
      ('reading', 'meeting'),
      ('kitchen', 'chicken'),
      ('doctor', 'dinner'),
      ('pizza', 'pasta'),
      ('coffee', 'toffee'),
      ('garden', 'guitar'),
      ('pillow', 'yellow'),
      ('school', 'scooter'),
      ('teacher', 'tractor'),
      ('student', 'studio'),
      ('ticket', 'pocket'),
      ('money', 'honey'),
      ('water', 'later'),
      ('walking', 'talking'),
      ('glasses', 'classes'),
      ('morning', 'evening'),
      ('family', 'friendly'),
      ('bus', 'van'),
      ('bread', 'bed'),
      ('apple', 'table'),
      ('email', 'mall'),
      ('holiday', 'hospital'),
      ('remote', 'report'),
    ];

    test('pairs that sound alike match', () {
      for (final (said, title) in matching) {
        expect(
          soundAlike(said, [SoundCandidate(title: title)]),
          title,
          reason: '$said -> $title',
        );
      }
    });

    test('pairs that do not sound alike are left alone', () {
      for (final (said, title) in different) {
        expect(
          soundAlike(said, [SoundCandidate(title: title)]),
          isNull,
          reason: '$said -> $title',
        );
      }
    });

    test('words of three letters or fewer must be equal', () {
      expect(soundAlike('cat', [const SoundCandidate(title: 'cot')]), isNull);
      expect(soundAlike('cat', [const SoundCandidate(title: 'cat')]), 'cat');
    });

    test('two equally close items give no suggestion', () {
      expect(
        soundAlike('interview', const [
          SoundCandidate(
            title: 'Internet',
            createdAtUtc: '2025-12-22T09:00:00Z',
          ),
          SoundCandidate(
            title: 'Internal',
            createdAtUtc: '2025-12-22T09:00:00Z',
          ),
        ]),
        isNull,
      );
    });

    test('a clearly newer open item is preferred', () {
      expect(
        soundAlike('interview', const [
          SoundCandidate(
            title: 'Internet',
            createdAtUtc: '2025-12-21T09:00:00Z',
          ),
          SoundCandidate(
            title: 'Internal',
            createdAtUtc: '2025-12-22T09:00:00Z',
          ),
        ]),
        'Internal',
      );
    });
  });

  group('did you mean', () {
    late Env env;
    late Rig rig;

    setUp(() {
      env = Env(now: DateTime.utc(2025, 12, 22, 9));
      rig = Rig(env);
    });

    tearDown(() => env.close());

    Future<List<Task>> tasks() => env.db.select(env.db.tasks).get();

    test(
      'delete asks, then yes deletes the same task and Undo restores it',
      () async {
        await env.tasks.createTask(
          title: 'Pay Internet bill',
          day: '2025-12-22',
        );

        await rig.engine.send('delete pay interview bill');

        expect(
          textsOf(await rig.chat()).last,
          'Did you mean "Pay Internet bill"?',
        );
        expect(await rig.engine.watchHints().first, ['Pay Internet bill']);

        await rig.engine.send('yes');
        final asking = lastCard(await rig.chat());
        expect(asking.state, CardState.asking);
        await rig.engine.confirm(asking.id);

        expect(await tasks(), isEmpty);
        final card = lastCard(await rig.chat());
        expect(card.canUndo, isTrue);
        expect(await rig.engine.undo(card.id), UndoAnswer.done);
        expect((await tasks()).single.title, 'Pay Internet bill');
      },
    );

    test('tapping the suggested title does the same as yes', () async {
      await env.tasks.createTask(
        title: 'Pay Internet bill',
        day: '2025-12-22',
        timeMinutes: 600,
      );

      await rig.engine.send('move interview to 5 pm');
      expect(await rig.engine.watchHints().first, ['Pay Internet bill']);

      await rig.engine.send('Pay Internet bill');

      expect((await tasks()).single.timeMinutes, 17 * 60);
    });

    test('finishing a habit by a sound-alike name logs it', () async {
      await env.habits.createHabit(name: 'Reading', kind: 'check');

      await rig.engine.send('finish reeding');
      expect(textsOf(await rig.chat()).last, 'Did you mean "Reading"?');

      await rig.engine.send('yes');

      final entry = await env.habits.entryOn(
        (await env.db.select(env.db.habits).get()).single.id,
        '2025-12-22',
      );
      expect(entry?.value, greaterThan(0));
    });

    test('an existing match never runs the sound check', () async {
      await env.tasks.createTask(title: 'Pay Internet bill', day: '2025-12-22');

      await rig.engine.send('delete pay internet bill');

      final asking = lastCard(await rig.chat());
      expect(asking.label, 'Should I delete this?');
      await rig.engine.confirm(asking.id);
      expect(await tasks(), isEmpty);
      expect(
        textsOf(await rig.chat()).any((t) => t.contains('Did you mean')),
        isFalse,
      );
    });

    test('adding a new thing never asks', () async {
      await env.tasks.createTask(title: 'Pay Internet bill', day: '2025-12-22');

      await rig.engine.send('add interview');

      expect((await tasks()).map((t) => t.title), contains('Interview'));
      expect(
        textsOf(await rig.chat()).any((t) => t.contains('Did you mean')),
        isFalse,
      );
    });

    test('a bill linked to a task is matched by its title', () async {
      final linked = await env.tasks.createTask(
        title: 'Pay broadband bill',
        day: '2025-12-22',
      );
      await env.money.addBill(
        title: 'Internet',
        amountMinor: 80000,
        dueDay: '2025-12-24',
        taskId: linked.id,
      );

      await rig.engine.send('delete pay interview bill');

      expect(
        textsOf(await rig.chat()).last,
        'Did you mean "Pay broadband bill"?',
      );
    });

    test(
      'two equally close items leave the ordinary no-match answer',
      () async {
        await env.tasks.createTask(title: 'Internet', day: '2025-12-22');
        await env.tasks.createTask(title: 'Internal', day: '2025-12-22');

        await rig.engine.send('delete interview');

        expect(
          textsOf(await rig.chat()).last,
          'I can\'t find a task called "interview". Did you mean '
          'Internal or Internet?',
        );
      },
    );
  });
}
