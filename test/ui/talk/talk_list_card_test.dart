import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/talk/talk_list_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

TalkListRow _taskRow(
  String id,
  String title, {
  String? right,
  bool done = false,
}) => TalkListRow(
  type: TalkListRowType.task,
  id: id,
  title: title,
  minutes: 14 * 60,
  right: right ?? '2:00 pm',
  done: done,
);

TextEntry _entry(TalkList list) => TextEntry(
  id: 'e1',
  text: 'Today you have ${list.rows.length} tasks.',
  list: list,
);

Widget _app(
  Env env,
  TextEntry entry, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  double width = 390,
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
          data: mq.copyWith(
            textScaler: TextScaler.linear(scale),
            size: Size(width, 844),
          ),
          child: child!,
        );
      },
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[TalkListCard(entry: entry)],
        ),
      ),
    ),
  );
}

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2026, 12, 23, 14));
  });

  tearDown(() => env.close());

  for (final Brightness brightness in <Brightness>[
    Brightness.light,
    Brightness.dark,
  ]) {
    testWidgets('card uses theme colours in ${brightness.name}', (
      WidgetTester tester,
    ) async {
      await env.tasks.createTask(
        title: 'Take a shower',
        day: '2026-12-23',
        timeMinutes: 14 * 60,
      );
      final TalkList list = TalkList(
        heading: 'Today, 1 task',
        kind: TalkListKind.tasks,
        day: '2026-12-23',
        rows: <TalkListRow>[_taskRow('t1', 'Take a shower', right: '2:00 pm')],
      );
      // The row id is the live task id, so replace the sample id.
      final Task task = (await env.tasks.occurrencesBetween(
        '2026-12-23',
        '2026-12-23',
      )).single.task;
      list.rows[0] = _taskRow(task.id, 'Take a shower', right: '2:00 pm');

      await tester.pumpWidget(_app(env, _entry(list), brightness: brightness));
      await tester.pumpAndSettle();

      final AuroraColors colors =
          (brightness == Brightness.dark
                  ? AuroraThemeData.dark()
                  : AuroraThemeData.light())
              .extension<AuroraTheme>()!
              .colors;
      expect(find.text('Today, 1 task'), findsOneWidget);
      expect(find.text('Take a shower'), findsOneWidget);
      expect(find.text('2:00 pm'), findsOneWidget);

      final bool hasCard = tester
          .widgetList<Container>(find.byType(Container))
          .any(
            (Container c) =>
                c.decoration is BoxDecoration &&
                (c.decoration! as BoxDecoration).color == colors.card,
          );
      expect(hasCard, isTrue);
      final bool hasPeach = tester
          .widgetList<Container>(find.byType(Container))
          .any(
            (Container c) =>
                c.decoration is BoxDecoration &&
                (c.decoration! as BoxDecoration).color == colors.peach,
          );
      expect(hasPeach, isTrue);
    });
  }

  testWidgets('more than eight rows shows eight and a Show more button', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final List<TalkListRow> rows = <TalkListRow>[];
    for (var i = 0; i < 13; i++) {
      final Task task = await env.tasks.createTask(
        title: 'Task $i',
        day: '2026-12-23',
      );
      rows.add(_taskRow(task.id, 'Task $i'));
    }
    final TalkList list = TalkList(
      heading: 'Today, 13 tasks',
      kind: TalkListKind.tasks,
      day: '2026-12-23',
      rows: rows,
    );
    await tester.pumpWidget(_app(env, _entry(list)));
    await tester.pumpAndSettle();

    expect(find.text('Task 7'), findsOneWidget);
    expect(find.text('Task 8'), findsNothing);
    expect(find.text('Show 5 more'), findsOneWidget);

    await tester.ensureVisible(find.text('Show 5 more'));
    await tester.tap(find.text('Show 5 more'));
    await tester.pumpAndSettle();
    expect(find.text('Task 12'), findsOneWidget);
    expect(find.text('Show less'), findsOneWidget);
  });

  testWidgets('large text puts the right text under the title, nothing cut', (
    WidgetTester tester,
  ) async {
    final Task task = await env.tasks.createTask(
      title: 'Take a long shower and wash your hair carefully',
      day: '2026-12-23',
      timeMinutes: 14 * 60,
    );
    final TalkList list = TalkList(
      heading: 'Today, 1 task',
      kind: TalkListKind.tasks,
      day: '2026-12-23',
      rows: <TalkListRow>[_taskRow(task.id, task.title, right: '2:00 pm')],
    );
    await tester.pumpWidget(_app(env, _entry(list), scale: 2, width: 360));
    await tester.pumpAndSettle();

    expect(find.text('2:00 pm'), findsOneWidget);
    expect(find.text(task.title), findsOneWidget);
  });

  testWidgets('ticking a task saves it, and Undo takes it back', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Task task = await env.tasks.createTask(
      title: 'Take a shower',
      day: '2026-12-23',
      timeMinutes: 14 * 60,
    );
    final TalkList list = TalkList(
      heading: 'Today, 1 task',
      kind: TalkListKind.tasks,
      day: '2026-12-23',
      rows: <TalkListRow>[_taskRow(task.id, 'Take a shower')],
    );
    await tester.pumpWidget(_app(env, _entry(list)));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Mark Take a shower done'));
    await tester.pumpAndSettle();
    var occ = await env.tasks.occurrencesBetween('2026-12-23', '2026-12-23');
    expect(occ.single.done, isTrue);

    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    occ = await env.tasks.occurrencesBetween('2026-12-23', '2026-12-23');
    expect(occ.single.done, isFalse);
    handle.dispose();
  });

  testWidgets('a deleted task is faded and has no tick', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final TalkList list = TalkList(
      heading: 'Today, 1 task',
      kind: TalkListKind.tasks,
      day: '2026-12-23',
      rows: <TalkListRow>[_taskRow('gone', 'Gone task')],
    );
    await tester.pumpWidget(_app(env, _entry(list)));
    await tester.pumpAndSettle();

    expect(find.text('Gone task'), findsOneWidget);
    expect(find.bySemanticsLabel('Mark Gone task done'), findsNothing);
    expect(
      tester
          .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
          .any((AnimatedOpacity o) => o.opacity == 0.45),
      isTrue,
    );
    handle.dispose();
  });

  testWidgets('screen reader gets the heading, one row label and a tick', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final Task task = await env.tasks.createTask(
      title: 'Take a shower',
      day: '2026-12-23',
      timeMinutes: 14 * 60,
    );
    final TalkList list = TalkList(
      heading: 'Today, 1 task',
      kind: TalkListKind.tasks,
      day: '2026-12-23',
      rows: <TalkListRow>[_taskRow(task.id, 'Take a shower')],
    );
    await tester.pumpWidget(_app(env, _entry(list)));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('Take a shower, 2:00 pm, not done'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Mark Take a shower done'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (Widget w) => w is Semantics && w.properties.header == true,
      ),
      findsOneWidget,
    );
    handle.dispose();
  });
}
