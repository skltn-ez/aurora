import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/agent/local/src/group_parser.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2025, 12, 22, 9)));
  tearDown(() => env.close());

  Future<TextEntry> lastAnswer(Rig rig) async =>
      (await rig.chat()).whereType<TextEntry>().last;

  Future<List<Task>> tasks() => env.db.select(env.db.tasks).get();

  Future<List<TaskGroup>> allGroups() => env.groups.groups();

  group('the parser reads a category request', () {
    const LocalAgentContext plain = LocalAgentContext();

    LocalAgentResult? read(String text, [LocalAgentContext ctx = plain]) =>
        parseGroupCommand(text, ctx);

    test('a move names the task and the category', () {
      final r = read('put wash scooter in the Home category');
      expect(r, isA<ChangeTask>());
      final c = r! as ChangeTask;
      expect(c.words, 'Wash scooter');
      expect(c.group, 'Home');
    });

    test('a known category needs no category word', () {
      const ctx = LocalAgentContext(groupNames: ['Study']);
      final r = read('put wash car in Study', ctx);
      expect(r, isA<ChangeTask>());
      expect((r! as ChangeTask).group, 'Study');
    });

    test('a create takes the name that was called', () {
      final r = read('create a category called Home');
      expect(r, isA<CreateGroup>());
      expect((r! as CreateGroup).name, 'Home');
    });

    test('a create without a name asks and saves nothing', () {
      final r = read('create a category');
      expect(r, isA<NotUnderstood>());
      final asked = r! as NotUnderstood;
      expect(asked.asks, isTrue);
      expect(asked.suggestion, 'What should the category be called?');
    });

    test('the last sentence being a create without a name asks', () {
      final r = read('add wash car. create a category');
      expect(r, isA<NotUnderstood>());
      expect(
        (r! as NotUnderstood).suggestion,
        'What should the category be called?',
      );
    });

    test('a create embedded in a reminder stays a reminder', () {
      expect(read('Remind me to create a group'), isNull);
      expect(read('I need to make a group'), isNull);
    });

    test('a bare name is one word and only when it can be one', () {
      expect(read('make a group call'), isNull);
      expect(read('create a group chat'), isNull);
      expect(read('create a category report for the boss'), isNull);
      expect(read('add a group photo to the album'), isNull);
      expect(read('make a group called Book Club'), isA<CreateGroup>());
    });

    test('a leading pronoun counts only with a group word or known group', () {
      expect(read('it in Home'), isNull);
      expect(read('This group meeting is at 5'), isNull);
      expect(read('That group project is due tomorrow'), isNull);
      const ctx = LocalAgentContext(groupNames: ['Home']);
      final r = read('that should go in the Home category', ctx);
      expect(r, isA<NotUnderstood>());
      expect((r! as NotUnderstood).asks, isTrue);
    });

    test('a group word that is not a name is not a category', () {
      expect(read('add photos to the group chat tomorrow'), isNull);
    });
  });

  group('the engine moves a task into a category', () {
    test('an existing category is reused, not made again', () async {
      await env.groups.createGroup(name: 'Home', color: kGroupColors.first.$2);
      final Rig rig = Rig(env);
      await env.tasks.createTask(title: 'Wash scooter', day: '2025-12-22');

      await rig.engine.send('put wash scooter in the Home category');

      expect((await tasks()).single.groupId, isNotNull);
      expect((await allGroups()).map((TaskGroup g) => g.name), ['Home']);
      final card = lastCard(await rig.chat());
      expect(card.label, 'Task moved');
      expect(card.detail, 'In Home');
    });

    test('a missing category is made and the move is one Undo', () async {
      final Rig rig = Rig(env);
      await env.tasks.createTask(title: 'Wash scooter', day: '2025-12-22');

      await rig.engine.send('put wash scooter in the Home category');

      final made = (await allGroups()).single;
      expect(made.name, 'Home');
      expect((await tasks()).single.groupId, made.id);
      final card = lastCard(await rig.chat());
      expect(card.label, 'Task moved');
      expect(card.detail, 'In Home, new category');

      expect(await rig.engine.undo(card.id), UndoAnswer.done);
      expect((await tasks()).single.groupId, isNull);
      expect(await allGroups(), isEmpty);
    });

    test('a task already in the category writes nothing', () async {
      final study = await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      );
      final Rig rig = Rig(env);
      await env.tasks.createTask(
        title: 'Read notes',
        day: '2025-12-22',
        groupId: study.id,
      );
      final before = (await env.db.select(env.db.changeLogs).get()).length;

      await rig.engine.send('put read notes in the Study category');

      final answer = await lastAnswer(rig);
      expect(answer.text, '"Read notes" is already set like that.');
      expect((await env.db.select(env.db.changeLogs).get()).length, before);
      expect((await tasks()).single.groupId, study.id);
    });

    test(
      'a grouping verb with no matching task adds one in the category',
      () async {
        final Rig rig = Rig(env);

        await rig.engine.send('add wash car to the Study group');

        final study = (await allGroups()).single;
        expect(study.name, 'Study');
        final one = (await tasks()).single;
        expect(one.title.toLowerCase(), contains('wash car'));
        expect(one.groupId, study.id);
      },
    );

    test('a group word that is not a category name stays a task', () async {
      final Rig rig = Rig(env);

      await rig.engine.send('add photos to the group chat tomorrow');

      expect(await allGroups(), isEmpty);
      final one = (await tasks()).single;
      expect(one.title.toLowerCase(), contains('photos'));
      expect(one.groupId, isNull);
    });

    test('a name over 20 letters is refused in a sentence', () async {
      final Rig rig = Rig(env);
      await env.tasks.createTask(title: 'Wash scooter', day: '2025-12-22');

      await rig.engine.send(
        'put wash scooter in the ABCDEFGHIJKLMNOPQRSTU category',
      );

      expect(await allGroups(), isEmpty);
      expect((await tasks()).single.groupId, isNull);
      expect(
        (await lastAnswer(rig)).text,
        'What should the category be called?',
      );
    });
  });

  group('without an AI key, sentences that once became tasks', () {
    for (final String text in <String>[
      'And also a little update on that previous scooter task. Create an category',
      'It under category name home',
    ]) {
      test('"$text" asks and saves nothing', () async {
        final Rig rig = Rig(env);
        await env.tasks.createTask(title: 'Wash scooter', day: '2025-12-22');

        await rig.engine.send(text);

        expect((await tasks()).single.title, 'Wash scooter');
        expect((await tasks()).single.groupId, isNull);
        expect(await allGroups(), isEmpty);
        expect((await lastAnswer(rig)).text, endsWith('?'));
      });
    }

    test('a day in the task words becomes its day, not its title', () async {
      final Rig rig = Rig(env);
      await rig.engine.send('add wash car tomorrow to the Study group');
      final one = (await tasks()).single;
      expect(one.title, 'Wash car');
      expect(one.day, '2025-12-23');
      expect((await allGroups()).single.name, 'Study');
    });

    test('a category that exists is not made twice', () async {
      await env.groups.createGroup(name: 'Home', color: kGroupColors.first.$2);
      final Rig rig = Rig(env);
      await rig.engine.send('create a category called home');
      expect(await allGroups(), hasLength(1));
      expect(
        (await lastAnswer(rig)).text,
        'You already have a category called "Home".',
      );
    });
  });

  group('the service can make and use categories', () {
    test(
      'change_task with a group creates it, moves, and undoes in one step',
      () async {
        final ai = FakeAi()
          ..script.add(
            claudeText(
              understandText([
                aiAction(
                  action: 'change_task',
                  task: 'wash scooter',
                  group: 'Home',
                ),
              ], answer: 'Moved it.'),
            ),
          );
        final Rig rig = Rig(env, transport: ai.transport);
        await rig.saveClaudeKey();
        await env.tasks.createTask(title: 'Wash scooter', day: '2025-12-22');

        await rig.engine.send('that one belongs with the chores');

        final made = (await allGroups()).single;
        expect(made.name, 'Home');
        expect((await tasks()).single.groupId, made.id);
        expect(await tasks(), hasLength(1));

        final card = lastCard(await rig.chat());
        expect(await rig.engine.undo(card.id), UndoAnswer.done);
        expect((await tasks()).single.groupId, isNull);
        expect(await allGroups(), isEmpty);
      },
    );

    test('an existing category is reused by the service', () async {
      await env.groups.createGroup(name: 'home', color: kGroupColors.first.$2);
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'change_task',
                task: 'wash scooter',
                group: 'home',
              ),
            ]),
          ),
        );
      final Rig rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();
      await env.tasks.createTask(title: 'Wash scooter', day: '2025-12-22');

      await rig.engine.send('that one goes with the chores');

      expect(await allGroups(), hasLength(1));
      expect((await tasks()).single.groupId, isNotNull);
    });

    test('create_group makes an empty category with its own Undo', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([aiAction(action: 'create_group', group: 'Home')]),
          ),
        );
      final Rig rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('start a category for the house');

      expect((await allGroups()).single.name, 'Home');
      final card = lastCard(await rig.chat());
      expect(card.label, 'Category added');
      expect(await rig.engine.undo(card.id), UndoAnswer.done);
      expect(await allGroups(), isEmpty);
    });

    test('add_task with a new group makes the category in one Undo', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(
            understandText([
              aiAction(
                action: 'add_task',
                title: 'Wash scooter',
                day: '2025-12-22',
                group: 'Home',
              ),
            ]),
          ),
        );
      final Rig rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('add washing the scooter to the house list');

      final made = (await allGroups()).single;
      expect(made.name, 'Home');
      final one = (await tasks()).single;
      expect(one.title, 'Wash scooter');
      expect(one.groupId, made.id);

      final card = lastCard(await rig.chat());
      expect(await rig.engine.undo(card.id), UndoAnswer.done);
      expect(await allGroups(), isEmpty);
      expect(await tasks(), isEmpty);
    });

    test('create_group with an empty name is refused', () async {
      final ai = FakeAi()
        ..script.add(
          claudeText(understandText([aiAction(action: 'create_group')])),
        );
      final Rig rig = Rig(env, transport: ai.transport);
      await rig.saveClaudeKey();

      await rig.engine.send('start a new category');

      expect(await allGroups(), isEmpty);
      expect(await tasks(), isEmpty);
    });
  });
}
