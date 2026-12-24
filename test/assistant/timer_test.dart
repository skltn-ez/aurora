import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/assistant/action_json.dart';
import 'package:aurora/assistant/actions.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/request.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support.dart';

void main() {
  late Env env;
  late TimerRepository timers;

  setUp(() {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    timers = TimerRepository(env.db, env.ctx);
  });
  tearDown(() => env.close());

  test('a timer starts at once, even with Ask before adding on', () async {
    await env.settings.setBool(SettingKeys.askBeforeAdding, true);
    final rig = Rig(env);
    await rig.engine.send('20 min timer for microwave');
    final List<CountdownTimer> all = await timers.all();
    expect(all, hasLength(1));
    expect(all.single.name, 'Microwave');
    expect(all.single.total, const Duration(minutes: 20));
    expect(
      all.single.endsAtUtc,
      env.clock.now.add(const Duration(minutes: 20)).toUtc(),
    );
    final CardEntry card = lastCard(await rig.chat());
    expect(card.state, CardState.added);
    expect(card.isTimer, isTrue);
    expect(card.label, 'Timer started');
  });

  test('a timer read whole never calls the AI', () async {
    final rig = Rig(env);
    await rig.saveClaudeKey();
    await rig.engine.send('20 min timer for microwave');
    expect(await timers.all(), hasLength(1));
  });

  test('a timer counts from the moment the message was sent', () async {
    final http.Response reply = claudeText(
      understandText([
        aiAction(action: 'start_timer', timerSeconds: 60, timerName: 'Pasta'),
      ]),
    );
    final AiTransport transport = AiTransport(
      client: MockClient((http.Request request) async {
        env.clock.advance(const Duration(seconds: 7));
        return reply;
      }),
      sleep: (Duration _) async {},
    );
    final rig = Rig(env, transport: transport);
    await rig.saveClaudeKey();
    await rig.engine.send('could you put the pasta on a timer');
    final CountdownTimer timer = (await timers.all()).single;
    expect(timer.name, 'Pasta');
    expect(
      timer.endsAtUtc,
      DateTime.utc(2025, 12, 22, 9, 1),
      reason: 'the 7 seconds spent asking the AI must not count',
    );
  });

  test('set a timer asks for the length and keeps the name', () async {
    final rig = Rig(env);
    await rig.engine.send('set a timer called laundry');
    expect(textsOf(await rig.chat()).last, 'How long should the timer be?');
    expect(await timers.all(), isEmpty);
    await rig.engine.send('10');
    final CountdownTimer timer = (await timers.all()).single;
    expect(timer.name, 'Laundry');
    expect(timer.total, const Duration(minutes: 10));
  });

  test('several timers in one message all start', () async {
    final rig = Rig(env);
    await rig.engine.send('set 2 timers: 5 min eggs and 10 min rice');
    final List<CountdownTimer> all = await timers.all();
    expect(all, hasLength(2));
    expect(all.map((CountdownTimer t) => t.name), ['Eggs', 'Rice']);
    expect(cardsOf(await rig.chat()), hasLength(2));
    expect(cardsOf(await rig.chat()).every((CardEntry c) => c.isTimer), isTrue);
  });

  test('an unnamed change asks which timer, then applies the answer', () async {
    final CountdownTimer microwave = await timers.start(
      length: const Duration(minutes: 5),
      name: 'Microwave',
    );
    final CountdownTimer rice = await timers.start(
      length: const Duration(minutes: 10),
      name: 'Rice',
    );
    final rig = Rig(env);
    await rig.engine.send('pause the timer');
    expect(textsOf(await rig.chat()).last, 'Which timer: Microwave or Rice?');
    expect(
      (await timers.byId(microwave.id))!.phaseAt(env.clock.now),
      TimerPhase.running,
    );
    await rig.engine.send('Rice');
    expect(
      (await timers.byId(rice.id))!.phaseAt(env.clock.now),
      TimerPhase.paused,
    );
  });

  test('cancel all timers cancels each of them', () async {
    final rig = Rig(env);
    await rig.engine.send('5 min timer for eggs');
    await rig.engine.send('10 min timer for rice');
    await rig.engine.send('cancel all timers');
    final all = await timers.all();
    expect(all.where((t) => t.cancelled), hasLength(2));
  });

  test('add time goes to the named timer', () async {
    final CountdownTimer rice = await timers.start(
      length: const Duration(minutes: 10),
      name: 'Rice',
    );
    final DateTime before = rice.endsAtUtc!;
    final rig = Rig(env);
    await rig.engine.send('add 5 minutes to the rice timer');
    final CountdownTimer after = (await timers.byId(rice.id))!;
    expect(after.endsAtUtc, before.add(const Duration(minutes: 5)));
    expect(lastCard(await rig.chat()).label, 'Timer changed');
  });

  test('a question reports the time left and the end time', () async {
    await timers.start(length: const Duration(minutes: 20), name: 'Microwave');
    env.clock.advance(const Duration(seconds: 30));
    final rig = Rig(env);
    await rig.engine.send('how long is left on the microwave');
    expect(
      textsOf(await rig.chat()).last,
      'Microwave timer: 19 min 30 s left, ends at 9:20 am.',
    );
  });

  test('no timers and any timers running', () async {
    final rig = Rig(env);
    await rig.engine.send('any timers running');
    expect(textsOf(await rig.chat()).last, 'No timers are running.');
    await timers.start(length: const Duration(minutes: 1), name: 'Tea');
    await rig.engine.send('any timers running');
    expect(
      textsOf(await rig.chat()).last,
      'Tea timer: 1 min left, ends at 9:01 am.',
    );
  });

  test('Undo of a start takes the timer away', () async {
    final rig = Rig(env);
    await rig.engine.send('10 min timer for tea');
    expect(await timers.all(), hasLength(1));
    final CardEntry card = lastCard(await rig.chat());
    expect(await rig.engine.undo(card.id), UndoAnswer.done);
    expect(await timers.all(), isEmpty);
  });

  test('Undo of a cancel brings the same timer back', () async {
    final CountdownTimer tea = await timers.start(
      length: const Duration(minutes: 15),
      name: 'Tea',
    );
    final DateTime ends = tea.endsAtUtc!;
    final rig = Rig(env);
    await rig.engine.send('cancel the tea timer');
    expect((await timers.byId(tea.id))!.cancelled, isTrue);
    final CardEntry card = lastCard(await rig.chat());
    expect(await rig.engine.undo(card.id), UndoAnswer.done);
    final CountdownTimer back = (await timers.byId(tea.id))!;
    expect(back.cancelled, isFalse);
    expect(back.endsAtUtc, ends);
  });

  test('timer actions round trip through action JSON', () {
    final DateTime sent = DateTime.utc(2025, 12, 22, 9);
    final start = actionFromJson(
      const StartTimerAction(seconds: 300, name: 'Tea').toJson(),
    );
    expect(start, isA<StartTimerAction>());
    final startBack = start! as StartTimerAction;
    expect(startBack.seconds, 300);
    expect(startBack.name, 'Tea');
    expect(startBack.fromUtc, isNull);

    final withFrom =
        actionFromJson(
              StartTimerAction(
                seconds: 90,
                name: 'Rice',
                fromUtc: sent,
              ).toJson(),
            )!
            as StartTimerAction;
    expect(withFrom.fromUtc, sent);

    final change = actionFromJson(
      const ChangeTimerAction(
        timerId: 't1',
        kind: 'addTime',
        name: 'Rice',
        seconds: 60,
      ).toJson(),
    );
    expect(change, isA<ChangeTimerAction>());
    final changeBack = change! as ChangeTimerAction;
    expect(changeBack.timerId, 't1');
    expect(changeBack.kind, 'addTime');
    expect(changeBack.name, 'Rice');
    expect(changeBack.seconds, 60);
  });

  test('a timer limit is shown as it is', () async {
    final rig = Rig(env);
    await rig.engine.send('25 hour timer');
    expect(
      textsOf(await rig.chat()).last,
      'A timer can be from 1 second to 24 hours.',
    );
  });

  test('the AI is told about at most five running timers', () async {
    for (var i = 0; i < 6; i++) {
      await timers.start(
        length: Duration(minutes: i + 1),
        name: 'Timer $i',
      );
    }
    final request = await RequestBuilder(
      db: env.db,
      ctx: env.ctx,
      tasks: env.tasks,
      memory: env.memory,
      settings: env.settings,
      money: env.money,
    ).build('pause the timer');
    expect(request.data.timerLines, hasLength(5));
    expect(request.data.timerLines.first, startsWith('Timer 0: 1 min left'));
  });

  test('AI start_timer, change_timer and timer_question work', () async {
    final ai = FakeAi()
      ..script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'start_timer',
              timerSeconds: 300,
              timerName: 'Pasta',
            ),
          ], answer: ''),
        ),
      )
      ..script.add(
        claudeText(
          understandText([
            aiAction(
              action: 'change_timer',
              timerChange: 'pause',
              timerName: 'Pasta',
            ),
          ], answer: ''),
        ),
      )
      ..script.add(
        claudeText(
          understandText([
            aiAction(action: 'timer_question', timerName: 'Pasta'),
          ], answer: ''),
        ),
      );
    final rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();

    await rig.engine.send('could you put the pasta on a timer');
    final CountdownTimer timer = (await timers.all()).single;
    expect(timer.name, 'Pasta');
    expect(timer.total, const Duration(minutes: 5));

    await rig.engine.send(
      'could you hold on with the pasta countdown for a bit',
    );
    expect(
      (await timers.byId(timer.id))!.phaseAt(env.clock.now),
      TimerPhase.paused,
    );

    await rig.engine.send('could you tell me how the kitchen timer is doing');
    expect(textsOf(await rig.chat()).last, 'Pasta timer: paused, 5 min left.');
  });
}
