import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

const String habitTestDay = '2025-12-22';

Widget habitApp(
  Env env,
  Widget home, {
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: Scaffold(body: home),
    ),
  );
}

Future<Env> seededEnv() async {
  final Env env = Env();
  await env.habits.createHabit(name: 'Read', kind: 'check');
  await env.habits.createHabit(
    name: 'Water',
    kind: 'count',
    goal: 8,
    unit: 'glasses',
  );
  await env.habits.createHabit(
    name: 'Wind down',
    kind: 'steps',
    steps: const <String>['Brush teeth', 'Read a chapter'],
  );
  return env;
}

/// A plain query, not a drift stream: awaiting `watchX().first` inside
/// testWidgets never finishes under the fake clock.
Future<String> habitIdNamed(Env env, String name) async {
  final List<Habit> all = await env.db.select(env.db.habits).get();
  return all.firstWhere((Habit h) => h.name == name).id;
}

Future<List<Habit>> allHabits(Env env) => env.db.select(env.db.habits).get();

/// Bounded settle: enough frames for writes, streams and animations, without
/// waiting forever if something keeps scheduling frames.
Future<void> settle(WidgetTester tester, [int frames = 40]) async {
  for (int i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
