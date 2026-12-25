import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/agenda_data.dart';
import 'package:aurora/ui/today/greetings.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

/// Monday 2025-12-22, 09:00 UTC.
final DateTime _monday = DateTime.utc(2025, 12, 22, 9);

Future<Env> _pump(
  WidgetTester tester, {
  DateTime? now,
  Size size = const Size(900, 2600),
  Brightness brightness = Brightness.light,
  AuroraLook look = AuroraLook.aurora,
  double textScale = 1,
  int seed = 1,
  Stream<List<TaskOccurrence>>? occurrences,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final Env env = Env(now: now ?? _monday);
  addTearDown(env.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
        if (occurrences != null)
          taskOccurrencesProvider.overrideWith((ref) => occurrences),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.dark
            ? AuroraThemeData.dark(look: look)
            : AuroraThemeData.light(look: look),
        builder: (BuildContext context, Widget? child) {
          final MediaQueryData mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          );
        },
        home: TodayPage(
          onOpenCalendars: _noop,
          onOpenFood: _noop,
          onOpenMoney: _noop,
          onOpenTalk: _noop,
          onOpenCamera: _noop,
          onOpenSettings: _noop,
          greetingRandom: Random(seed),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return env;
}

void _noop() {}

/// Taps through the pool, at most once around, to a line with [name] in it.
Future<void> _tapToName(WidgetTester tester, String name) async {
  for (int i = 0; i < 2 * greetEmpty.length; i++) {
    if (_greeting(tester).contains(name)) return;
    await tester.tap(find.byType(GreetingTitle));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
}

String _greeting(WidgetTester tester) =>
    tester.widget<GreetingTitle>(find.byType(GreetingTitle)).text;

Future<void> _restart(WidgetTester tester, Env env, {int seed = 99}) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AuroraThemeData.light(),
        home: TodayPage(greetingRandom: Random(seed)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    final Uint8List bytes = File('assets/fonts/Yellowtail-Regular.ttf')
        .readAsBytesSync();
    await (FontLoader(
      'Yellowtail',
    )..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)))).load();
  });

  testWidgets('empty pool, tap advances, restart keeps the line, no log', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, seed: 7);
    final int logsBefore =
        (await env.db.select(env.db.changeLogs).get()).length;

    final String first = _greeting(tester);
    expect(first, isIn(greetEmpty.map((String l) => greetWith(l, ''))));
    final SemanticsNode node = tester.getSemantics(find.byType(GreetingTitle));
    expect(
      node,
      isSemantics(
        label: first,
        hint: 'Shows another greeting',
        isHeader: true,
        isButton: true,
      ),
    );

    await tester.tap(find.byType(GreetingTitle));
    await tester.pumpAndSettle();
    final String second = _greeting(tester);
    expect(second, isNot(first));
    expect(second, isIn(greetEmpty.map((String l) => greetWith(l, ''))));

    final int logsAfter = (await env.db.select(env.db.changeLogs).get()).length;
    expect(logsAfter, logsBefore);

    final String? stored = await env.settings.getString(
      SettingKeys.greetingState,
    );
    expect(stored, isNotNull);
    expect(
      GreetingState.decode(stored).activePool,
      greetingPoolKey(GreetingPool.empty),
    );

    await _restart(tester, env, seed: 99);
    expect(_greeting(tester), second);
    handle.dispose();
  });

  testWidgets('done pool when every today item is ticked', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, seed: 3);
    final Task task = await env.tasks.createTask(
      title: 'Call mum',
      day: '2025-12-22',
      who: 'user',
    );
    await env.tasks.setDone(task.id, '2025-12-22', true);
    await tester.pumpAndSettle();
    expect(
      _greeting(tester),
      isIn(greetDone.map((String l) => greetWith(l, ''))),
    );
  });

  testWidgets('a late task is never joked about', (WidgetTester tester) async {
    final Env env = await _pump(tester, seed: 3);
    await env.tasks.createTask(
      title: 'Call mum',
      day: '2025-12-22',
      timeMinutes: 8 * 60,
      who: 'user',
    );
    await tester.pumpAndSettle();
    final String line = _greeting(tester);
    expect(line, isNot(isIn(greetDone.map((String l) => greetWith(l, '')))));
    expect(
      line,
      isIn(
        greetingLines(
          GreetingPool.morning,
          _monday,
        ).map((String l) => greetWith(l, '')),
      ),
    );
  });

  testWidgets('an overdue task keeps the part-of-day greeting', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, seed: 3);
    await env.tasks.createTask(
      title: 'Pay rent',
      day: '2025-12-21',
      who: 'user',
    );
    await tester.pumpAndSettle();
    expect(
      _greeting(tester),
      isIn(
        greetingLines(
          GreetingPool.morning,
          _monday,
        ).map((String l) => greetWith(l, '')),
      ),
    );
  });

  testWidgets('an unpaid bill shown on Today blocks the done pool', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, seed: 3);
    final Task task = await env.tasks.createTask(
      title: 'Internet',
      day: '2025-12-22',
      who: 'user',
    );
    await env.money.addBill(
      title: 'Internet',
      amountMinor: 150000,
      dueDay: '2025-12-22',
      taskId: task.id,
      who: 'user',
    );
    await env.tasks.setDone(task.id, '2025-12-22', true);
    await tester.pumpAndSettle();
    expect(
      _greeting(tester),
      isIn(
        greetingLines(
          GreetingPool.morning,
          _monday,
        ).map((String l) => greetWith(l, '')),
      ),
    );
  });

  testWidgets('weekday lines join the part-of-day pool', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, seed: 5);
    await env.tasks.createTask(
      title: 'Call mum',
      day: '2025-12-22',
      who: 'user',
    );
    await tester.pumpAndSettle();
    // One full round shows every line of the part of the day and of Monday.
    final int pool = greetMorning.length + greetMonday.length;
    final Set<String> seen = <String>{};
    for (int i = 0; i < pool; i++) {
      seen.add(_greeting(tester));
      await tester.tap(find.byType(GreetingTitle));
      await tester.pumpAndSettle();
    }
    expect(seen, hasLength(pool));
    expect(seen, containsAll(greetMonday.map((String l) => greetWith(l, ''))));
  });

  testWidgets('setting off shows the plain first line and cannot be tapped', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Env env = await _pump(tester, seed: 4);
    await env.settings.setBool(SettingKeys.playfulGreetings, false);
    await tester.pumpAndSettle();

    expect(_greeting(tester), 'Morning');
    final SemanticsNode node = tester.getSemantics(find.byType(GreetingTitle));
    expect(
      node,
      isSemantics(label: 'Morning', isHeader: true, isButton: false),
    );
    expect(node.hint, isEmpty);

    final String? before = await env.settings.getString(
      SettingKeys.greetingState,
    );
    await tester.tap(find.byType(GreetingTitle));
    await tester.pumpAndSettle();
    expect(_greeting(tester), 'Morning');
    expect(await env.settings.getString(SettingKeys.greetingState), before);
    handle.dispose();
  });

  testWidgets('loading uses the plain first line and remembers nothing', (
    WidgetTester tester,
  ) async {
    final StreamController<List<TaskOccurrence>> pending =
        StreamController<List<TaskOccurrence>>();
    addTearDown(pending.close);
    final Env env = await _pump(tester, seed: 4, occurrences: pending.stream);
    await tester.pumpAndSettle();

    expect(_greeting(tester), 'Morning');
    expect(await env.settings.getString(SettingKeys.greetingState), isNull);
  });

  testWidgets('the name from Settings is used in the greeting', (
    WidgetTester tester,
  ) async {
    final Env env = await _pump(tester, seed: 4);
    await env.settings.setString(SettingKeys.userName, 'Devin');
    await tester.pumpAndSettle();
    await _tapToName(tester, 'Devin');
    expect(_greeting(tester), contains('Devin'));
  });

  group('fit', () {
    final List<String> lines = <String>[
      for (final List<String> pool in <List<String>>[
        greetMorning,
        greetAfternoon,
        greetEvening,
        greetNight,
        greetDone,
        greetEmpty,
        greetMonday,
        greetFriday,
        greetWeekend,
      ])
        ...pool,
    ];

    for (final double width in <double>[170, 210]) {
      for (final double scale in <double>[1, 2]) {
        testWidgets('all lines fit at ${width.toInt()} wide x$scale', (
          WidgetTester tester,
        ) async {
          for (final String line in lines) {
            for (final String name in <String>['', 'Bartholomew Longname']) {
              final String text = greetWith(line, name);
              tester.view.physicalSize = Size(width + 150, 900);
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.reset);
              await tester.pumpWidget(
                MaterialApp(
                  theme: AuroraThemeData.light(),
                  builder: (BuildContext context, Widget? child) {
                    final MediaQueryData mq = MediaQuery.of(context);
                    return MediaQuery(
                      data: mq.copyWith(textScaler: TextScaler.linear(scale)),
                      child: child!,
                    );
                  },
                  home: Scaffold(
                    body: Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[GreetingTitle(text: text)],
                        ),
                      ),
                    ),
                  ),
                ),
              );
              await tester.pump();
              expect(
                tester.takeException(),
                isNull,
                reason: '$text at width $width scale $scale',
              );
              final Text widget = tester.widget<Text>(find.byType(Text));
              expect(widget.maxLines, 2);
              expect(widget.overflow, TextOverflow.ellipsis);
            }
          }
        });
      }
    }

    testWidgets('every look and both brightnesses render the greeting', (
      WidgetTester tester,
    ) async {
      for (final AuroraLook look in AuroraLook.values) {
        for (final Brightness brightness in Brightness.values) {
          await _pump(
            tester,
            seed: 1,
            size: const Size(320, 900),
            brightness: brightness,
            look: look,
            textScale: 2,
          );
          expect(_greeting(tester), isNotEmpty);
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('320 wide, large text, long name shows a greeting', (
      WidgetTester tester,
    ) async {
      final Env env = await _pump(
        tester,
        seed: 1,
        size: const Size(320, 900),
        textScale: 2,
      );
      await env.settings.setString(
        SettingKeys.userName,
        'Bartholomew Longname',
      );
      await tester.pumpAndSettle();
      await _tapToName(tester, 'Bartholomew');
      expect(_greeting(tester), contains('Bartholomew'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('base font size follows the design formula', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AuroraThemeData.light(),
          home: const Scaffold(
            body: SizedBox(width: 600, child: GreetingTitle(text: 'Evening')),
          ),
        ),
      );
      final Text text = tester.widget<Text>(find.byType(Text));
      expect(text.style!.fontSize, 38);
    });
  });
}
