/// Dragging routine steps into another order in the habit form.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/habit_form.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';
import 'habit_test_support.dart';

const List<String> _abc = <String>['Make Bed', 'Morning Brush', 'Night Brush'];

Future<Habit> _routine(Env env, [List<String> steps = _abc]) =>
    env.habits.createHabit(name: 'Habits', kind: 'steps', steps: steps);

Future<List<String>> _bodies(Env env) async {
  final List<HabitStep> rows = await env.db.select(env.db.habitSteps).get();
  rows.sort((HabitStep a, HabitStep b) => a.position.compareTo(b.position));
  return rows.map((HabitStep s) => s.body).toList();
}

Future<void> _open(
  WidgetTester tester,
  Env env,
  String id, {
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    habitApp(
      env,
      Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => showHabitForm(context, habitId: id),
          child: const Text('open'),
        ),
      ),
      brightness: brightness,
    ),
  );
  await tester.tap(find.text('open'));
  await settle(tester);
}

Finder _handle(int number) =>
    find.bySemanticsLabel(RegExp('Drag to move step $number\\b'));

Future<TestGesture> _lift(WidgetTester tester, int number, double dy) async {
  final TestGesture finger = await tester.startGesture(
    tester.getCenter(find.byIcon(Icons.drag_indicator).at(number - 1)),
  );
  await tester.pump(const Duration(milliseconds: 50));
  for (int i = 0; i < 10; i++) {
    await finger.moveBy(Offset(0, dy / 10));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 300));
  return finger;
}

void main() {
  test('done steps follow their step, and undo puts both back', () async {
    final Env env = Env();
    addTearDown(env.close);
    final Habit habit = await _routine(env);
    await env.habits.setEntry(
      habitId: habit.id,
      day: '2025-12-21',
      doneSteps: <int>{0},
    );
    await env.habits.toggleStep(habit.id, habitTestDay, 0);

    await env.habits.updateHabit(
      habit,
      steps: const <String>['Night Brush', 'New', 'Make Bed'],
      stepsFrom: const <int?>[2, null, 0],
    );
    expect(await _bodies(env), <String>['Night Brush', 'New', 'Make Bed']);
    expect((await env.habits.entryOn(habit.id, habitTestDay))!.doneSteps, '2');
    expect((await env.habits.entryOn(habit.id, '2025-12-21'))!.doneSteps, '0');

    await env.history.undoLatest();
    expect(await _bodies(env), _abc);
    expect((await env.habits.entryOn(habit.id, habitTestDay))!.doneSteps, '0');
  });

  test('removing a ticked step does not tick the one after it', () async {
    final Env env = Env();
    addTearDown(env.close);
    final Habit habit = await _routine(env);
    await env.habits.toggleStep(habit.id, habitTestDay, 0);
    await env.habits.updateHabit(
      habit,
      steps: const <String>['Morning Brush', 'Night Brush'],
      stepsFrom: const <int?>[1, 2],
    );
    expect((await env.habits.entryOn(habit.id, habitTestDay))!.doneSteps, '');
  });

  testWidgets('dragging a handle changes the order that is saved', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final Env env = Env();
    addTearDown(env.close);
    final Habit habit = await _routine(env);
    await env.habits.toggleStep(habit.id, habitTestDay, 2);
    await _open(tester, env, habit.id);
    expect(_handle(3), findsOneWidget);

    final TestGesture finger = await _lift(tester, 3, -125);
    await finger.up();
    await settle(tester);
    await tester.tap(find.text('Save habit'));
    await settle(tester);

    expect(await _bodies(env), <String>[
      'Night Brush',
      'Make Bed',
      'Morning Brush',
    ]);
    expect((await env.habits.entryOn(habit.id, habitTestDay))!.doneSteps, '0');
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('text typed before a drag moves with its step', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final Habit habit = await _routine(env);
    await _open(tester, env, habit.id);
    await tester.enterText(find.byType(TextField).at(1), 'Open curtains');
    await tester.pump();

    final TestGesture finger = await _lift(tester, 1, 70);
    await finger.up();
    await settle(tester);
    await tester.tap(find.text('Save habit'));
    await settle(tester);

    expect(await _bodies(env), <String>[
      'Morning Brush',
      'Open curtains',
      'Night Brush',
    ]);
  });

  testWidgets('a drag near the bottom edge scrolls a long routine', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final List<String> many = <String>[for (int i = 1; i <= 16; i++) 'Step $i'];
    final Habit habit = await _routine(env, many);
    await _open(tester, env, habit.id);
    final ScrollableState sheet = tester.state<ScrollableState>(
      find
          .ancestor(
            of: find.byType(ReorderableListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(sheet.position.pixels, 0);

    final double top = tester
        .getCenter(find.byIcon(Icons.drag_indicator).first)
        .dy;
    final TestGesture finger = await _lift(tester, 1, 735 - top);
    for (int i = 0; i < 60; i++) {
      await finger.moveBy(Offset(0, i.isEven ? 1 : -1));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(sheet.position.pixels, greaterThan(100));
    await finger.up();
    await settle(tester);
    final double rest = sheet.position.pixels;
    await settle(tester);
    expect(sheet.position.pixels, rest);
    await tester.tap(find.text('Save habit'));
    await settle(tester);
    expect((await _bodies(env)).indexOf('Step 1'), greaterThan(8));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a step on its own has no handle', (WidgetTester tester) async {
    final Env env = Env();
    addTearDown(env.close);
    final Habit habit = await _routine(env, const <String>['Make Bed']);
    await _open(tester, env, habit.id);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
  });

  // Pictures for a person to look at: AURORA_SHOTS=folder flutter test ...
  final String? shots = Platform.environment['AURORA_SHOTS'];
  for (final Brightness brightness in Brightness.values) {
    testWidgets('picture, ${brightness.name}', (WidgetTester tester) async {
      await tester.runAsync(() async {
        for (final (String family, String path) in <(String, String)>[
          ('Albert Sans', 'assets/fonts/AlbertSans.ttf'),
          ('MaterialIcons', Platform.environment['AURORA_ICONS']!),
        ]) {
          final Uint8List bytes = await File(path).readAsBytes();
          await (FontLoader(family)
                ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes))))
              .load();
        }
      });
      final Env env = Env();
      addTearDown(env.close);
      final Habit habit = await _routine(env);
      await _open(tester, env, habit.id, brightness: brightness);
      final TestGesture finger = await _lift(tester, 3, -75);
      final RenderView view = tester.binding.renderViews.first;
      await tester.runAsync(() async {
        // ignore: invalid_use_of_protected_member
        final OffsetLayer layer = view.layer! as OffsetLayer;
        final ui.Image image = await layer.toImage(
          Offset.zero & const Size(390, 844),
          pixelRatio: 2,
        );
        final ByteData? png = await image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        await File('$shots/${brightness.name}.png')
            .writeAsBytes(png!.buffer.asUint8List());
      });
      await finger.up();
      await settle(tester);
    }, skip: shots == null);
  }
}
