import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/action_json.dart';
import 'package:aurora/assistant/actions.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/group_words.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  group('extractGroup', () {
    late TaskGroup study;
    late TaskGroup work;
    late TaskGroup library;
    late List<TaskGroup> groups;

    setUp(() {
      const now = '2025-01-01T00:00:00.000Z';
      study = const TaskGroup(
        id: 'g-study',
        name: 'Study',
        color: 0xFF7B4FD9,
        position: 0,
        createdAtUtc: now,
      );
      work = const TaskGroup(
        id: 'g-work',
        name: 'Work',
        color: 0xFF0E8A8A,
        position: 1,
        createdAtUtc: now,
      );
      library = const TaskGroup(
        id: 'g-library',
        name: 'Library',
        color: 0xFFC2472D,
        position: 2,
        createdAtUtc: now,
      );
      groups = [study, work, library];
    });

    test('matches "in <name>" and removes it', () {
      final r = extractGroup('finish the essay in Study', groups);
      expect(r.text, 'finish the essay');
      expect(r.group?.id, 'g-study');
    });

    test('matches "#<name>" case-insensitively', () {
      final r = extractGroup('finish the essay #study', groups);
      expect(r.text, 'finish the essay');
      expect(r.group?.id, 'g-study');
    });

    test('matches "in my <name> group"', () {
      final r = extractGroup('finish the essay in my Study group', groups);
      expect(r.text, 'finish the essay');
      expect(r.group?.id, 'g-study');
    });

    test('matches "to <name> group"', () {
      final r = extractGroup('add finish the essay to Study group', groups);
      expect(r.text, 'add finish the essay');
      expect(r.group?.id, 'g-study');
    });

    test('going to a study group is a plan, not a group', () {
      final r = extractGroup('go to study group tomorrow', groups);
      expect(r.text, 'go to study group tomorrow');
      expect(r.group, isNull);
    });

    test('stands before "5pm", "every day" and "in 2 hours"', () {
      for (final when in ['at 5pm', 'every day', 'in 2 hours']) {
        final r = extractGroup('finish the essay in Study $when', groups);
        expect(r.text, 'finish the essay $when');
        expect(r.group?.id, 'g-study');
      }
    });

    test('stands before day and time words', () {
      final r = extractGroup(
        'finish the essay in Study tomorrow at 5 pm',
        groups,
      );
      expect(r.text, 'finish the essay tomorrow at 5 pm');
      expect(r.group?.id, 'g-study');
    });

    test('stands after day and time words', () {
      final r = extractGroup(
        'finish the essay tomorrow at 5 pm in Study',
        groups,
      );
      expect(r.text, 'finish the essay tomorrow at 5 pm');
      expect(r.group?.id, 'g-study');
    });

    test('stands between day and time words', () {
      final r = extractGroup(
        'finish the essay tomorrow in Study at 5 pm',
        groups,
      );
      expect(r.text, 'finish the essay tomorrow at 5 pm');
      expect(r.group?.id, 'g-study');
    });

    test('longest name wins', () {
      final reading = const TaskGroup(
        id: 'g-reading',
        name: 'Reading',
        color: 0xFF2E8BD8,
        position: 3,
        createdAtUtc: '2025-01-01T00:00:00.000Z',
      );
      final readingList = const TaskGroup(
        id: 'g-rl',
        name: 'Reading List',
        color: 0xFFD6457A,
        position: 4,
        createdAtUtc: '2025-01-01T00:00:00.000Z',
      );
      final r = extractGroup('buy book in Reading List', [
        reading,
        readingList,
      ]);
      expect(r.group?.id, 'g-rl');
      expect(r.text, 'buy book');
    });

    test('no group match leaves text unchanged', () {
      final r = extractGroup('finish the essay tomorrow', groups);
      expect(r.text, 'finish the essay tomorrow');
      expect(r.group, isNull);
    });

    test('study in Library is not a match for group Study', () {
      final r = extractGroup('study in Library', [study]);
      expect(r.text, 'study in Library');
      expect(r.group, isNull);
    });

    test('I have to be in work clothes tomorrow is not a match for Work', () {
      final r = extractGroup('I have to be in work clothes tomorrow', [work]);
      expect(r.text, 'I have to be in work clothes tomorrow');
      expect(r.group, isNull);
    });

    test('leaving no title keeps the text as it was', () {
      final r = extractGroup('#Study', [study]);
      expect(r.text, '#Study');
      expect(r.group, isNull);
    });

    test('leaving only day/time words keeps the text as it was', () {
      final r = extractGroup('in Study tomorrow at 5 pm', [study]);
      expect(r.text, 'in Study tomorrow at 5 pm');
      expect(r.group, isNull);
    });

    test('matches whole name with signs and spaces', () {
      final cpp = const TaskGroup(
        id: 'g-cpp',
        name: 'C++',
        color: 0xFF7B4FD9,
        position: 0,
        createdAtUtc: '2025-01-01T00:00:00.000Z',
      );
      final myProject = const TaskGroup(
        id: 'g-mp',
        name: 'My Project',
        color: 0xFF0E8A8A,
        position: 1,
        createdAtUtc: '2025-01-01T00:00:00.000Z',
      );
      final r1 = extractGroup('fix bug in C++', [cpp]);
      expect(r1.text, 'fix bug');
      expect(r1.group?.id, 'g-cpp');
      final r2 = extractGroup('plan in my My Project group', [myProject]);
      expect(r2.text, 'plan');
      expect(r2.group?.id, 'g-mp');
    });

    test('hash form allows spaces left out of the name', () {
      final myProject = const TaskGroup(
        id: 'g-mp',
        name: 'My Project',
        color: 0xFF0E8A8A,
        position: 1,
        createdAtUtc: '2025-01-01T00:00:00.000Z',
      );
      final r = extractGroup('plan #MyProject tomorrow', [myProject]);
      expect(r.text, 'plan tomorrow');
      expect(r.group?.id, 'g-mp');
    });

    test('does not extract for non-task results', () {
      final r = extractTaskGroup('spent 500 in Study', [
        study,
      ], const Question(kind: QuestionKind.today));
      expect(r.group, isNull);
      expect(r.text, 'spent 500 in Study');
    });

    test('extracts for NeedsTitle (task add path)', () {
      final r = extractTaskGroup('remind me in Study tomorrow at 5 pm', [
        study,
      ], NeedsTitle(day: DateTime(2025, 12, 23), time: const LocalTime(17, 0)));
      expect(r.group?.id, 'g-study');
      expect(r.text, 'remind me tomorrow at 5 pm');
    });

    test('old addTask action json without group still loads', () {
      final a = actionFromJson(const {
        't': 'addTask',
        'title': 'Essay',
        'day': '2025-12-23',
        'time': 1020,
        'lead': 0,
        'repeat': '',
      });
      expect(a, isA<AddTaskAction>());
      final task = a! as AddTaskAction;
      expect(task.groupId, isNull);
      expect(task.groupName, isNull);
    });
  });

  group('engine group integration', () {
    late Env env;

    setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
    tearDown(() => env.close());

    Future<TaskGroup> studyGroup() =>
        env.groups.createGroup(name: 'Study', color: kGroupColors.first.$2);

    test('adds task to group and card shows group after day/time', () async {
      final study = await studyGroup();
      final rig = Rig(env);

      await rig.engine.send('finish the essay in Study tomorrow at 5 pm');

      final tasks = await env.db.select(env.db.tasks).get();
      expect(tasks, hasLength(1));
      expect(tasks.single.title, 'Finish the essay');
      expect(tasks.single.day, '2025-12-23');
      expect(tasks.single.timeMinutes, 17 * 60);
      expect(tasks.single.groupId, study.id);

      final card = lastCard(await rig.chat());
      expect(card.detail, 'Tomorrow, 5:00 pm, Study');
    });

    test('one Undo removes the grouped task (same single change)', () async {
      await studyGroup();
      final rig = Rig(env);
      await rig.engine.send('finish the essay #study tomorrow');

      final card = lastCard(await rig.chat());
      expect(await rig.engine.undo(card.id), UndoAnswer.done);
      expect(await env.db.select(env.db.tasks).get(), isEmpty);
    });

    test('"finish" still marks an open task done, group or not', () async {
      await studyGroup();
      final rig = Rig(env);
      await rig.engine.send('add write the essay');
      await rig.engine.send('finish the essay in Study');

      final tasks = await env.db.select(env.db.tasks).get();
      expect(tasks, hasLength(1));
      expect(tasks.single.done, isTrue);
    });

    test('"finish" with no group and no such task adds nothing', () async {
      await studyGroup();
      final rig = Rig(env);
      await rig.engine.send('finish the essay');
      expect(await env.db.select(env.db.tasks).get(), isEmpty);
    });

    test('confirmation card keeps group until task is made', () async {
      await studyGroup();
      await env.settings.setBool(SettingKeys.askBeforeAdding, true);
      final rig = Rig(env);

      await rig.engine.send('finish the essay in Study tomorrow at 5 pm');
      var card = lastCard(await rig.chat());
      expect(card.state, CardState.asking);
      expect(card.detail, 'Tomorrow, 5:00 pm, Study');
      expect(await env.db.select(env.db.tasks).get(), isEmpty);

      await rig.engine.confirm(card.id);
      final tasks = await env.db.select(env.db.tasks).get();
      expect(tasks.single.groupId, isNotNull);
      expect(tasks.single.title, 'Finish the essay');
    });

    test('title question keeps group until the task is made', () async {
      final study = await studyGroup();
      final rig = Rig(env);

      await rig.engine.send('remind me in Study tomorrow at 5 pm');
      expect(await env.db.select(env.db.tasks).get(), isEmpty);

      await rig.engine.send('finish the essay');
      final tasks = await env.db.select(env.db.tasks).get();
      expect(tasks, hasLength(1));
      expect(tasks.single.title, 'Finish the essay');
      expect(tasks.single.groupId, study.id);
      expect(tasks.single.day, '2025-12-23');
      expect(tasks.single.timeMinutes, 17 * 60);
    });

    test('deleted group before answer adds task without group', () async {
      final study = await studyGroup();
      final rig = Rig(env);

      await rig.engine.send('remind me in Study tomorrow at 5 pm');
      await env.groups.deleteGroup(study.id);

      await rig.engine.send('finish the essay');
      final tasks = await env.db.select(env.db.tasks).get();
      expect(tasks, hasLength(1));
      expect(tasks.single.groupId, isNull);
      final card = lastCard(await rig.chat());
      expect(card.detail, isNot(contains('Study')));
    });

    test(
      'deleted group before confirming asking card adds without group',
      () async {
        final study = await studyGroup();
        await env.settings.setBool(SettingKeys.askBeforeAdding, true);
        final rig = Rig(env);

        await rig.engine.send('finish the essay in Study tomorrow');
        await env.groups.deleteGroup(study.id);

        final card = lastCard(await rig.chat());
        await rig.engine.confirm(card.id);
        final tasks = await env.db.select(env.db.tasks).get();
        expect(tasks, hasLength(1));
        expect(tasks.single.groupId, isNull);
      },
    );

    test(
      'does not change a meal, spending, habit, question or memory',
      () async {
        await studyGroup();
        final rig = Rig(env);

        await rig.engine.send('I had 2 eggs for breakfast');
        final meals = await env.db.select(env.db.meals).get();
        expect(meals, isNotEmpty);
        expect(await env.db.select(env.db.tasks).get(), isEmpty);

        await rig.engine.send('spent 450 on lunch');
        final tx = await env.db.select(env.db.transactions).get();
        expect(tx, isNotEmpty);
        expect(tx.single.note, isNot(contains('Study')));

        await rig.engine.send('remember that I like tea');
        final facts = await env.db.select(env.db.memoryFacts).get();
        expect(facts, isNotEmpty);

        await rig.engine.send('what is next');
        // no crash, no task created by question
        expect(await env.db.select(env.db.tasks).get(), isEmpty);
      },
    );

    test('does not change an existing task edit', () async {
      await studyGroup();
      final rig = Rig(env);
      await rig.engine.send('remind me to call mum tomorrow');
      final before = (await env.db.select(env.db.tasks).get()).single;

      await rig.engine.send('move call mum to friday');
      final after = (await env.db.select(env.db.tasks).get()).single;
      expect(after.id, before.id);
      expect(after.groupId, isNull); // not assigned by the move
    });

    test('AI service sees original text but task gets group', () async {
      final study = await studyGroup();
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'add_task',
                title: 'finish the essay',
                day: '2025-12-23',
                time: '17:00',
              ),
            ], answer: 'I can add that.'),
          ),
        );
      final rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send(
        'I should get round to that essay in Study tomorrow at 5 pm',
      );

      // Text sent to the AI service is unchanged.
      expect(ai.requests, isNotEmpty);
      final body = ai.requests.single.body;
      expect(
        body,
        contains('I should get round to that essay in Study tomorrow at 5 pm'),
      );

      // The task from the service still gets the group.
      final tasks = await env.db.select(env.db.tasks).get();
      expect(tasks, hasLength(1));
      expect(tasks.single.groupId, study.id);
      expect(tasks.single.title, 'Finish the essay');
    });
  });
}
