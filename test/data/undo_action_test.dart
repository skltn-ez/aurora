import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Env env;
  late HistoryRepository history;
  const day = '2025-12-22';

  setUp(() {
    env = Env();
    history = HistoryRepository(env.db, env.ctx);
  });
  tearDown(() => env.close());

  Future<List<String>> titles() async => [
    for (final o in await env.tasks.occurrencesBetween(day, day)) o.task.title,
  ];

  test('undoes its own changes and leaves later ones alone', () async {
    final action = await history.runUndoable(() async {
      await env.tasks.createTask(title: 'One', day: day);
      await env.tasks.createTask(title: 'Two', day: day);
    });
    await env.tasks.createTask(title: 'From Aurora', day: day, who: 'aurora');

    expect(action.changeIds, hasLength(2));
    expect(await history.undoAction(action), isA<UndoApplied>());
    expect(await titles(), ['From Aurora']);
    expect(await history.undoAction(action), isA<UndoAlreadyDone>());
  });

  test('a failing action changes nothing', () async {
    await expectLater(
      history.runUndoable(() async {
        await env.tasks.createTask(title: 'One', day: day);
        throw StateError('stop');
      }),
      throwsStateError,
    );
    expect(await titles(), isEmpty);
  });

  test('undo is all or nothing', () async {
    late Task one;
    final action = await history.runUndoable(() async {
      one = await env.tasks.createTask(title: 'One', day: day);
      await env.tasks.createTask(title: 'Two', day: day);
    });
    await env.tasks.updateTask(one.copyWith(title: 'One, changed'));

    expect(await history.undoAction(action), isA<UndoConflict>());
    expect(await titles(), containsAll(['One, changed', 'Two']));
  });

  test('an action that changed nothing has nothing to undo', () async {
    final action = await history.runUndoable(() async {});
    expect(action.isEmpty, isTrue);
    expect(await history.undoAction(action), isA<UndoNotFound>());
  });
}
