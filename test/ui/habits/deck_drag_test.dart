import 'package:aurora/data/data.dart';
import 'package:aurora/ui/habits/habit_view.dart';
import 'package:aurora/ui/habits/today_habits_deck.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/task_rows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

HabitVm _vm(String id) => HabitVm(
  habit: Habit(
    id: id,
    name: id,
    kind: 'check',
    weekdays: '0,1,2,3,4,5,6',
    auto: false,
    note: '',
    atMost: false,
    gapNudge: true,
    source: 'user',
    createdAtUtc: '2025-12-22T00:00:00Z',
    updatedAtUtc: '2025-12-22T00:00:00Z',
  ),
  steps: const <HabitStep>[],
  entry: null,
  progress: _progress,
  today: '2025-12-22',
);

late HabitProgress _progress;

void main() {
  late ScrollController scroll;
  late List<String> opened;
  late List<String> tapped;

  setUp(() async {
    scroll = ScrollController();
    opened = <String>[];
    tapped = <String>[];
    final Env env = Env();
    final Habit h = await env.habits.createHabit(name: 'x', kind: 'check');
    _progress = await env.habits.progress(h.id);
    await env.close();
  });

  Future<void> pump(WidgetTester tester, List<String> names) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AuroraThemeData.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: Column(
              children: <Widget>[
                const SizedBox(height: 300, child: Text('above')),
                TodayHabitDeck(
                  habits: <HabitVm>[for (final String n in names) _vm(n)],
                  onTap: (HabitVm vm) => tapped.add(vm.id),
                  onOpen: (HabitVm vm) => opened.add(vm.id),
                ),
                const SizedBox(height: 1200),
              ],
            ),
          ),
        ),
      ),
    );
    scroll.jumpTo(100);
    await tester.pumpAndSettle();
  }

  Finder card(String id) => find.byKey(ValueKey<String>('deck-$id'));

  /// The name of the habit whose card is on top, read from the dots.
  String top(WidgetTester tester, List<String> names) => names.firstWhere(
    (String n) => tester
        .widgetList<Semantics>(find.byType(Semantics))
        .any(
          (Semantics s) =>
              s.properties.label == 'Show $n' && s.properties.selected == true,
        ),
  );

  const List<String> names = <String>['A', 'B', 'C'];

  for (final (String way, Offset by, String next) in <(String, Offset, String)>[
    ('left', const Offset(-100, 10), 'B'),
    ('right', const Offset(100, 10), 'C'),
    ('up', const Offset(10, -100), 'B'),
    ('down', const Offset(10, 100), 'C'),
  ]) {
    testWidgets('a long drag $way moves the card, not the page', (
      WidgetTester tester,
    ) async {
      await pump(tester, names);
      final Finder title = find.descendant(
        of: card('A'),
        matching: find.text('A'),
      );
      final Offset before = tester.getTopLeft(title);
      final TestGesture g = await tester.startGesture(
        tester.getCenter(card('A')) - const Offset(60, 0),
      );
      await g.moveBy(by / 2);
      await tester.pump();
      await g.moveBy(by / 2);
      await tester.pump();
      final Offset moved = tester.getTopLeft(title) - before;
      expect(moved.dx, closeTo(by.dx, 12));
      expect(moved.dy, closeTo(by.dy, 12));
      expect(scroll.offset, 100);
      await g.up();
      await tester.pumpAndSettle();
      expect(top(tester, names), next);
      expect(scroll.offset, 100);
      expect(opened, isEmpty);
      expect(tapped, isEmpty);
    });
  }

  testWidgets('a held card can wander anywhere while the page stays still', (
    WidgetTester tester,
  ) async {
    await pump(tester, names);
    final TestGesture g = await tester.startGesture(
      tester.getCenter(card('A')),
    );
    for (final Offset step in const <Offset>[
      Offset(-30, 0),
      Offset(0, 200),
      Offset(0, -400),
      Offset(30, 180),
      Offset(10, 30),
    ]) {
      await g.moveBy(step);
      await tester.pump();
      expect(scroll.offset, 100);
    }
    // Back near the start: it returns to its place.
    await g.up();
    await tester.pumpAndSettle();
    expect(top(tester, names), 'A');
    expect(opened, isEmpty);
  });

  testWidgets('one big first move is still the card, not the page', (
    WidgetTester tester,
  ) async {
    await pump(tester, names);
    final TestGesture g = await tester.startGesture(
      tester.getCenter(card('A')),
    );
    await g.moveBy(const Offset(0, -150));
    await tester.pump();
    expect(scroll.offset, 100);
    await g.up();
    await tester.pumpAndSettle();
    expect(scroll.offset, 100);
    expect(top(tester, names), 'B');
  });

  testWidgets('outside the cards the page scrolls', (
    WidgetTester tester,
  ) async {
    await pump(tester, names);
    await tester.dragFrom(const Offset(200, 60), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(100));
    expect(top(tester, names), 'A');
  });

  testWidgets('a second finger and a cancelled drag change nothing', (
    WidgetTester tester,
  ) async {
    await pump(tester, names);
    final Offset at = tester.getCenter(card('A'));
    final TestGesture first = await tester.startGesture(at);
    await first.moveBy(const Offset(-40, 0));
    await tester.pump();
    final TestGesture second = await tester.startGesture(
      at + const Offset(30, 10),
      pointer: 7,
    );
    await second.moveBy(const Offset(0, 90));
    await tester.pump();
    await second.up();
    await tester.pump();
    await first.moveBy(const Offset(-60, 0));
    await tester.pump();
    await first.cancel();
    await tester.pumpAndSettle();
    expect(top(tester, names), 'A');
    expect(opened, isEmpty);
  });

  testWidgets('a tap opens the card, also after a drag that went back', (
    WidgetTester tester,
  ) async {
    await pump(tester, names);
    final Offset at = tester.getCenter(card('A')) - const Offset(60, 0);
    await tester.dragFrom(at, const Offset(20, 25));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(opened, <String>['A']);
  });

  testWidgets('one habit alone moves a little and comes back', (
    WidgetTester tester,
  ) async {
    await pump(tester, <String>['A']);
    await tester.dragFrom(tester.getCenter(card('A')), const Offset(20, -160));
    await tester.pumpAndSettle();
    expect(card('A'), findsOneWidget);
    expect(scroll.offset, 100);
    expect(opened, isEmpty);
  });

  testWidgets('"Tomorrow, 11:30 am" stays on one line beside a title', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(386, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AuroraThemeData.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: TaskRow(
              title: 'Pick up',
              done: false,
              repeats: false,
              trailing: 'Tomorrow, 11:30 am',
              checkLabel: 'Mark as done: Pick up',
              onToggle: () {},
              onOpen: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Tomorrow, 11:30 am'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
