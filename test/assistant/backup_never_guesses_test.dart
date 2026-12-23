import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import '../agent/remote/support.dart' show actionBody;
import 'support.dart';

/// With an AI set up, the built-in parser saves only clear requests. Bare
/// words are the AI's to read, and a question when it cannot answer.
void main() {
  late Env env;
  late FakeAi ai;
  late Rig rig;

  setUp(() async {
    env = Env(now: DateTime.utc(2025, 12, 22, 9));
    ai = FakeAi();
    rig = Rig(env, transport: ai.transport);
    await rig.saveClaudeKey();
  });
  tearDown(() => env.close());

  Future<List<String>> titles() async => <String>[
    for (final Task t in await env.db.select(env.db.tasks).get()) t.title,
  ];

  Object unreadable() => claudeText('{"answer":"Done.","actions":"what"}');

  test('an answer that cannot be read is asked for once more', () async {
    ai.script.addAll(<Object>[
      unreadable(),
      claudeText(understandText([actionBody(title: 'Buy stamps')])),
    ]);
    await rig.engine.send('put stamps down for me');
    expect(ai.requests, hasLength(2));
    expect(await titles(), <String>['Buy stamps']);
  });

  test('only once more: then bare words become a question', () async {
    ai.script.addAll(<Object>[unreadable(), unreadable()]);
    await rig.engine.send('sounds good to me');
    expect(ai.requests, hasLength(2));
    expect(await titles(), isEmpty);
    final List<String> texts = textsOf(await rig.chat());
    expect(texts.last, contains('say "add sounds good to me"'));
  });

  test('a clear reminder is still saved when the AI fails', () async {
    ai.script.addAll(<Object>[unreadable(), unreadable()]);
    await rig.engine.send('remind me to call sam at 3 pm');
    expect(await titles(), <String>['Call sam']);
  });

  test('the words of the AI win over a guess, also with a day', () async {
    ai.script.add(claudeText(understandText([], answer: 'What sort of plan?')));
    await rig.engine.send('sort something out for today');
    expect(await titles(), isEmpty);
    expect(textsOf(await rig.chat()).last, 'What sort of plan?');
  });
}
