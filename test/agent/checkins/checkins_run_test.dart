import 'package:aurora/agent/checkins/checkins.dart';
import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// One bill due in three days, so one money suggestion fires.
Future<void> dueBill(Env env, {String title = 'Electricity'}) =>
    env.money.addBill(title: title, amountMinor: 450000, dueDay: '2025-12-25');

/// Two missed 9 am tasks and one open 9 am task later on: a slipping task.
Future<String> slippingTask(Env env) async {
  await env.tasks.createTask(
    title: 'Call bank',
    day: '2025-12-20',
    timeMinutes: 540,
  );
  await env.tasks.createTask(
    title: 'Pay tax form',
    day: '2025-12-21',
    timeMinutes: 545,
  );
  return (await env.tasks.createTask(
    title: 'Dentist',
    day: '2025-12-23',
    timeMinutes: 540,
  )).id;
}

void main() {
  test('an empty database makes no suggestions and no notification', () async {
    final env = envAt();
    addTearDown(env.close);
    final result = await runAt(env, kNow);
    expect(result.created, isEmpty);
    expect(result.closed, 0);
    expect(result.notification, isNull);
    expect(result.memoryProposed, isFalse);
  });

  test(
    'a new suggestion is stored with its action and notified once',
    () async {
      final env = envAt();
      addTearDown(env.close);
      await dueBill(env);
      final result = await runAt(env, kNow);
      expect(result.created, hasLength(1));
      final row = result.created.single;
      expect(row.kind, 'money');
      expect(row.state, 'open');
      expect(row.payload, contains('"type":"billReminder"'));
      expect(row.payload, contains('"notified":true'));
      expect(result.notification, 'A bill is due soon.');
      expect(result.notification, isNot(matches(RegExp(r'\d'))));

      // A second run the same day stays quiet and adds nothing.
      final again = await runAt(env, kNow.add(const Duration(hours: 1)));
      expect(again.created, isEmpty);
      expect(again.notification, isNull);
    },
  );

  test('one new suggestion per group a day', () async {
    final env = envAt();
    addTearDown(env.close);
    await dueBill(env);
    await dueBill(env, title: 'Water');
    final result = await runAt(env, kNow);
    expect(result.created, hasLength(1));
  });

  test('at most three open, one per group', () async {
    final env = envAt();
    addTearDown(env.close);
    await dueBill(env);
    await slippingTask(env);
    // Calories over on three logged days (food group).
    for (final day in ['2025-12-16', '2025-12-17', '2025-12-19']) {
      await env.food.createMeal(
        day: day,
        mealType: 'Dinner',
        items: const [MealItemDraft(name: 'Pizza', kcal: 2600)],
      );
    }
    // Plan mornings (insights group): ten morning finishes, three open tasks.
    for (var i = 0; i < 10; i++) {
      final day = '2025-12-${10 + i}';
      final id = (await env.tasks.createTask(
        title: 'Done $i',
        day: day,
        timeMinutes: 540,
      )).id;
      await env.tasks.setDone(id, day, true);
    }
    for (var i = 0; i < 3; i++) {
      await env.tasks.createTask(title: 'Open $i', day: '2025-12-2${3 + i}');
    }
    final result = await runAt(env, kNow);
    expect(result.created, hasLength(3));
    final groups = [for (final s in result.created) s.payload!];
    expect(groups.where((p) => p.contains('"group":"food"')), isEmpty);
    expect(groups.where((p) => p.contains('"group":"money"')), hasLength(1));
  });

  test('a declined suggestion stays away for 30 days', () async {
    final env = envAt();
    addTearDown(env.close);
    await slippingTask(env);
    final first = await runAt(env, kNow);
    expect(first.created, hasLength(1));
    await env.suggestions.decide(first.created.single.id, 'dismissed');

    final later = await runAt(env, kNow.add(const Duration(days: 29)));
    expect(later.created, isEmpty);
  });

  test(
    'an expired suggestion comes back when its reason does, next day',
    () async {
      final env = envAt();
      addTearDown(env.close);
      await dueBill(env);
      final first = await runAt(env, kNow);
      final pay = await env.tasks.createTask(
        title: 'Pay Electricity',
        day: '2025-12-24',
      );
      await runAt(env, kNow.add(const Duration(hours: 1)));
      await env.tasks.deleteTask(pay.id);

      // Same day: the money group already had its one new suggestion today.
      final sameDay = await runAt(env, kNow.add(const Duration(hours: 2)));
      expect(sameDay.created, isEmpty);

      final nextDay = await runAt(env, kNow.add(const Duration(days: 1)));
      expect(nextDay.created, hasLength(1));
      expect(nextDay.created.single.id, isNot(first.created.single.id));
      expect(
        (await allSuggestions(env)).where((s) => s.state == 'expired'),
        hasLength(1),
      );
    },
  );

  test('an accepted suggestion is not repeated for the same thing', () async {
    final env = envAt();
    addTearDown(env.close);
    await dueBill(env);
    final first = await runAt(env, kNow);
    await checkInsFor(env).accept(first.created.single.id);
    final later = await runAt(env, kNow.add(const Duration(days: 1)));
    expect(later.created, isEmpty);
  });

  test('an open suggestion whose reason ended closes itself', () async {
    final env = envAt();
    addTearDown(env.close);
    await dueBill(env);
    final first = await runAt(env, kNow);
    expect(first.created, hasLength(1));
    await env.tasks.createTask(title: 'Pay Electricity', day: '2025-12-24');

    final result = await runAt(env, kNow.add(const Duration(hours: 1)));
    expect(result.closed, 1);
    final row = (await allSuggestions(env)).single;
    expect(row.state, 'expired');
    expect(row.decidedAtUtc, isNotNull);
  });

  test(
    'a switched-off group is not suggested and its open ones close',
    () async {
      final env = envAt();
      addTearDown(env.close);
      await slippingTask(env);
      await runAt(env, kNow);
      await env.settings.setBool('suggestionsSchedule', false);
      final result = await runAt(env, kNow.add(const Duration(hours: 1)));
      expect(result.closed, 1);
      expect(result.created, isEmpty);
      expect(await openSuggestions(env), isEmpty);
    },
  );

  group('quiet hours and the open app', () {
    test(
      'nothing is stored or notified at 23:30 (quiet hours past midnight)',
      () async {
        final env = envAt(atDay('2025-12-22', 23, 30));
        addTearDown(env.close);
        await dueBill(env);
        final result = await runAt(env, atDay('2025-12-22', 23, 30));
        expect(result.created, isEmpty);
        expect(result.notification, isNull);
      },
    );

    test('still quiet at 06:59 and free at 07:00', () async {
      final env = envAt();
      addTearDown(env.close);
      await dueBill(env);
      expect(
        (await runAt(env, atDay('2025-12-22', 6, 59))).notification,
        isNull,
      );
      // The first run was quiet, so the day's notification is still open.
      expect(
        (await runAt(env, atDay('2025-12-22', 7))).notification,
        isNotNull,
      );
    });

    test('a quiet run does not use up the day', () async {
      final env = envAt();
      addTearDown(env.close);
      await dueBill(env);
      expect((await runAt(env, atDay('2025-12-22', 23))).created, isEmpty);
      final noon = await runAt(env, atDay('2025-12-22', 12));
      expect(noon.notification, 'A bill is due soon.');
    });

    test('quiet hours switched off allows a late notification', () async {
      final env = envAt();
      addTearDown(env.close);
      await dueBill(env);
      await env.settings.setBool('quietHours', false);
      final result = await runAt(env, atDay('2025-12-22', 23, 30));
      expect(result.notification, isNotNull);
    });

    test(
      'quiet hours use the device zone and equal ends never silence',
      () async {
        final offset = StepZone([(DateTime.utc(2000), -300)]);
        final now = DateTime.utc(2025, 12, 22, 11, 30);
        final env = Env(now: now, zone: 'America/New_York', zones: offset);
        addTearDown(env.close);
        // 06:30 local is inside the default 22:00 to 07:00 window.
        expect(await inQuietHours(env.settings, env.db, env.ctx, now), isTrue);
        await env.settings.setInt(SettingKeys.quietFromMinutes, 600);
        await env.settings.setInt(SettingKeys.quietToMinutes, 600);
        expect(await inQuietHours(env.settings, env.db, env.ctx, now), isFalse);
      },
    );

    test('no notification when the app was open in the last hour', () async {
      final env = envAt();
      addTearDown(env.close);
      await dueBill(env);
      final recent = await runAt(
        env,
        kNow,
        lastAppOpen: () async => kNow.subtract(const Duration(minutes: 10)),
      );
      expect(recent.notification, isNull);
    });

    test(
      'a notification when the app was last open over an hour ago',
      () async {
        final env = envAt();
        addTearDown(env.close);
        await dueBill(env);
        final old = await runAt(
          env,
          kNow,
          lastAppOpen: () async => kNow.subtract(const Duration(minutes: 61)),
        );
        expect(old.notification, isNotNull);
      },
    );
  });

  test('two runs at once store each suggestion once', () async {
    final env = envAt();
    addTearDown(env.close);
    await dueBill(env);
    final runs = checkInsFor(env);
    final results = await Future.wait([runs.run(kNow), runs.run(kNow)]);
    final created = results.fold<int>(0, (n, r) => n + r.created.length);
    expect(created, 1);
    expect(await openSuggestions(env), hasLength(1));
  });

  group('accept', () {
    test('applies the change, and undo puts it back', () async {
      final env = envAt();
      addTearDown(env.close);
      await dueBill(env);
      final run = await runAt(env, kNow);
      final id = run.created.single.id;
      final history = HistoryRepository(env.db, env.clock.ctx);

      final result = await checkInsFor(env).accept(id);
      expect(result, isA<CheckInAccepted>());
      final handle = (result as CheckInAccepted).action;
      expect(handle.isEmpty, isFalse);
      final made = await env.tasks.occurrencesBetween(
        '2025-12-25',
        '2025-12-25',
      );
      expect(
        made.map((TaskOccurrence o) => o.task.title),
        contains('Pay Electricity'),
      );
      expect((await allSuggestions(env)).single.state, 'accepted');

      final undone = await history.undoAction(handle);
      expect(undone, isA<UndoApplied>());
      final after = await env.tasks.occurrencesBetween(
        '2025-12-25',
        '2025-12-25',
      );
      expect(
        after.map((TaskOccurrence o) => o.task.title),
        isNot(contains('Pay Electricity')),
      );
      expect((await allSuggestions(env)).single.state, 'open');
    });

    test('does nothing when the task was moved since', () async {
      final env = envAt();
      addTearDown(env.close);
      final dentist = await slippingTask(env);
      final run = await runAt(env, kNow);
      final id = run.created.single.id;

      final task = await (env.db.select(
        env.db.tasks,
      )..where((Tasks t) => t.id.equals(dentist))).getSingle();
      await env.tasks.updateTask(task.copyWith(timeMinutes: const Value(600)));

      final result = await checkInsFor(env).accept(id);
      expect(result, isA<CheckInUnchanged>());
      expect((result as CheckInUnchanged).reason, contains('moved'));
      expect((await allSuggestions(env)).single.state, 'open');
    });

    test('an answered suggestion says so', () async {
      final env = envAt();
      addTearDown(env.close);
      await dueBill(env);
      final id = (await runAt(env, kNow)).created.single.id;
      await checkInsFor(env).accept(id);
      final again = await checkInsFor(env).accept(id);
      expect(again, isA<CheckInNotOpen>());
    });

    test('an unknown id is reported as missing', () async {
      final env = envAt();
      addTearDown(env.close);
      expect(await checkInsFor(env).accept('nope'), isA<CheckInMissing>());
    });
  });

  group('noticed patterns', () {
    Future<void> sameDinner(Env env) async {
      for (final day in [
        '2025-12-16',
        '2025-12-17',
        '2025-12-18',
        '2025-12-19',
      ]) {
        await env.food.createMeal(
          day: day,
          mealType: 'Dinner',
          items: const [MealItemDraft(name: 'Dal', kcal: 500)],
        );
      }
    }

    test('the same meal on four of the last seven days is proposed', () async {
      final env = envAt();
      addTearDown(env.close);
      await sameDinner(env);
      final result = await runAt(env, kNow);
      expect(result.memoryProposed, isTrue);
      final proposals = await env.db.select(env.db.memoryProposals).get();
      expect(proposals, hasLength(1));
      expect(proposals.single.state, 'pending');
      expect(proposals.single.content, 'Often has Dal for dinner.');
    });

    test('three days of the same meal is just under the limit', () async {
      final env = envAt();
      addTearDown(env.close);
      await env.food.createMeal(
        day: '2025-12-17',
        mealType: 'Dinner',
        items: const [MealItemDraft(name: 'Dal', kcal: 500)],
      );
      await env.food.createMeal(
        day: '2025-12-18',
        mealType: 'Dinner',
        items: const [MealItemDraft(name: 'Dal', kcal: 500)],
      );
      await env.food.createMeal(
        day: '2025-12-19',
        mealType: 'Dinner',
        items: const [MealItemDraft(name: 'Dal', kcal: 500)],
      );
      final result = await runAt(env, kNow);
      expect(result.memoryProposed, isFalse);
    });

    test('nothing is proposed when noticing patterns is off', () async {
      final env = envAt();
      addTearDown(env.close);
      await sameDinner(env);
      await env.settings.setBool('noticePatterns', false);
      final result = await runAt(env, kNow);
      expect(result.memoryProposed, isFalse);
      expect(await env.db.select(env.db.memoryProposals).get(), isEmpty);
    });
  });
}
