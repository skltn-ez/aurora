import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('expire closes an open suggestion with no change-log row', () async {
    final env = Env();
    addTearDown(env.close);
    final s = await env.suggestions.create(kind: 'task', title: 'Move it');
    final before = (await env.db.select(env.db.changeLogs).get()).length;

    await env.suggestions.expire(s.id);

    final row = await (env.db.select(
      env.db.suggestions,
    )..where((x) => x.id.equals(s.id))).getSingle();
    expect(row.state, 'expired');
    expect(row.decidedAtUtc, isNotNull);
    expect((await env.db.select(env.db.changeLogs).get()).length, before);
  });

  test('expire does nothing to a suggestion already answered', () async {
    final env = Env();
    addTearDown(env.close);
    final s = await env.suggestions.create(kind: 'task', title: 'Move it');
    await env.suggestions.decide(s.id, 'accepted');

    await env.suggestions.expire(s.id);

    final row = await (env.db.select(
      env.db.suggestions,
    )..where((x) => x.id.equals(s.id))).getSingle();
    expect(row.state, 'accepted');
  });

  test('an expired suggestion is not open and is not a decline', () async {
    final env = Env();
    addTearDown(env.close);
    final s = await env.suggestions.create(kind: 'task', title: 'Move it');
    await env.suggestions.expire(s.id);
    expect(await env.suggestions.watchOpen().first, isEmpty);
  });
}
