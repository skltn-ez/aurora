import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Env env;

  setUp(() => env = Env(now: DateTime.utc(2026, 12, 23, 9)));
  tearDown(() => env.close());

  test('"add it as income" asks and writes only chat messages', () async {
    final Rig rig = Rig(env);
    final Map<String, int> before = await rowCounts(env.db);

    await rig.engine.send('add it as income');

    final Map<String, int> after = await rowCounts(env.db);
    for (final String table in before.keys) {
      if (table == 'chat_messages') continue;
      expect(after[table], before[table], reason: table);
    }
    expect(after['chat_messages'], greaterThan(before['chat_messages']!));
    expect(
      textsOf(await rig.chat()).join(' '),
      contains(
        'What should I add? Say it in one message, such as "2000 income '
        'from my brother".',
      ),
    );
  });
}
