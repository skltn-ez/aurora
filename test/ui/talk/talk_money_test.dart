import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/talk/talk_bubbles.dart';
import 'package:aurora/ui/talk/talk_cards.dart';
import 'package:aurora/ui/talk/talk_list_card.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(Env env, Widget child, {required ThemeData theme}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            size: const Size(320, 844),
            textScaler: TextScaler.linear(2.0),
          ),
          child: child!,
        );
      },
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: child,
        ),
      ),
    ),
  );
}

Iterable<(Brightness, AuroraLook, ThemeData, AuroraColors)> _looks() sync* {
  for (final Brightness brightness in Brightness.values) {
    for (final AuroraLook look in AuroraLook.values) {
      final ThemeData data = AuroraThemeData.of(brightness, look: look);
      yield (brightness, look, data, data.extension<AuroraTheme>()!.colors);
    }
  }
}

bool _hasColour(WidgetTester tester, Color colour) => tester
    .widgetList<Container>(find.byType(Container))
    .any(
      (Container c) =>
          c.decoration is BoxDecoration &&
          (c.decoration! as BoxDecoration).color == colour,
    );

bool _hasTextColour(WidgetTester tester, Color colour) => tester
    .widgetList<Text>(find.byType(Text))
    .any((Text t) => t.style?.color == colour);

void main() {
  late Env env;

  setUp(() {
    env = Env(now: DateTime.utc(2026, 12, 24, 10));
  });

  tearDown(() => env.close());

  testWidgets(
    'user bubble highlights money green and time peach in every look',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const String text = 'spent Rs 2,000 at 10 am';
      const UserEntry entry = UserEntry(
        id: 'u1',
        text: text,
        marks: <TextMark>[
          TextMark(6, 14, MarkKind.money),
          TextMark(18, 23, MarkKind.time),
        ],
      );
      final SemanticsHandle handle = tester.ensureSemantics();
      for (final (Brightness _, AuroraLook _, ThemeData theme, AuroraColors c)
          in _looks()) {
        await tester.pumpWidget(
          _app(env, const TalkUserBubble(entry: entry), theme: theme),
        );
        await tester.pumpAndSettle();
        expect(_hasColour(tester, c.money), isTrue, reason: 'money chip');
        expect(_hasTextColour(tester, c.moneyInk), isTrue, reason: 'money ink');
        expect(_hasColour(tester, c.peach), isTrue, reason: 'time stays peach');
        expect(tester.takeException(), isNull);
      }
      final SemanticsNode node = tester.getSemantics(
        find.bySemanticsLabel(text),
      );
      expect('Rs 2,000'.allMatches(node.label).length, 1);
      handle.dispose();
    },
  );

  testWidgets('a plain answer highlights currency amounts in every look', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const String text = 'Rs 2,000 left this month, about Rs 65 a day.';
    const TextEntry entry = TextEntry(id: 't1', text: text);
    final SemanticsHandle handle = tester.ensureSemantics();
    for (final (Brightness _, AuroraLook _, ThemeData theme, AuroraColors c)
        in _looks()) {
      await tester.pumpWidget(
        _app(env, const TalkTextBubble(entry: entry), theme: theme),
      );
      await tester.pumpAndSettle();
      expect(_hasColour(tester, c.money), isTrue, reason: 'answer money chip');
      expect(_hasTextColour(tester, c.moneyInk), isTrue, reason: 'answer ink');
      expect(tester.takeException(), isNull);
      final SemanticsNode node = tester.getSemantics(
        find.bySemanticsLabel(text),
      );
      expect('Rs 2,000'.allMatches(node.label).length, 1);
    }
    handle.dispose();
  });

  testWidgets('money cards highlight the amount in every look', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const CardEntry entry = CardEntry(
      id: 'c1',
      kind: CardKind.money,
      state: CardState.added,
      label: 'Spending added',
      title: 'Lunch',
      detail: 'Rs 450, Eating out',
    );
    for (final (Brightness _, AuroraLook _, ThemeData theme, AuroraColors c)
        in _looks()) {
      await tester.pumpWidget(
        _app(env, const TalkCardView(entry: entry, faded: false), theme: theme),
      );
      await tester.pumpAndSettle();
      expect(_hasColour(tester, c.money), isTrue, reason: 'card money chip');
      expect(_hasTextColour(tester, c.moneyInk), isTrue, reason: 'card ink');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a bill card shows the bill amount once in its own chip', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Task task = await env.tasks.createTask(
      title: 'Pay Internet bill (2,000)',
      day: '2026-12-24',
    );
    await env.money.addBill(
      title: 'Internet',
      amountMinor: 200000,
      dueDay: '2026-12-25',
      taskId: task.id,
    );
    final CardEntry entry = CardEntry(
      id: 'c-bill',
      kind: CardKind.task,
      state: CardState.added,
      label: 'Task added',
      title: task.title,
      detail: 'Tomorrow',
      targetId: task.id,
    );
    final SemanticsHandle handle = tester.ensureSemantics();
    for (final (Brightness _, AuroraLook _, ThemeData theme, AuroraColors c)
        in _looks()) {
      await tester.pumpWidget(
        _app(env, TalkCardView(entry: entry, faded: false), theme: theme),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pay Internet bill'), findsOneWidget);
      expect(find.text('Rs 2,000'), findsOneWidget);
      expect(find.text('Pay Internet bill (2,000)'), findsNothing);
      expect(_hasColour(tester, c.money), isTrue, reason: 'bill money chip');
      expect(_hasTextColour(tester, c.moneyInk), isTrue, reason: 'bill ink');
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Rs 2,000'), findsOneWidget);
      final SemanticsNode amount = tester.getSemantics(
        find.bySemanticsLabel('Rs 2,000'),
      );
      expect(amount.label, 'Rs 2,000');
    }
    final Task stored = (await env.db.select(env.db.tasks).get()).single;
    expect(stored.title, 'Pay Internet bill (2,000)');
    handle.dispose();
  });

  testWidgets('a bill card keeps a bracket that is not the bill amount', (
    WidgetTester tester,
  ) async {
    final Task task = await env.tasks.createTask(
      title: 'Pay Internet bill (3,000)',
      day: '2026-12-24',
    );
    await env.money.addBill(
      title: 'Internet',
      amountMinor: 200000,
      dueDay: '2026-12-25',
      taskId: task.id,
    );
    await tester.pumpWidget(
      _app(
        env,
        TalkCardView(
          entry: CardEntry(
            id: 'c-bill',
            kind: CardKind.task,
            state: CardState.added,
            label: 'Task added',
            title: task.title,
            targetId: task.id,
          ),
          faded: false,
        ),
        theme: AuroraThemeData.light(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pay Internet bill (3,000)'), findsOneWidget);
    expect(find.text('Rs 2,000'), findsOneWidget);
  });

  testWidgets('a task with no bill has no money chip', (
    WidgetTester tester,
  ) async {
    final Task task = await env.tasks.createTask(
      title: 'Pay Internet bill (2,000)',
      day: '2026-12-24',
    );
    await tester.pumpWidget(
      _app(
        env,
        TalkCardView(
          entry: CardEntry(
            id: 'c-task',
            kind: CardKind.task,
            state: CardState.added,
            label: 'Task added',
            title: task.title,
            targetId: task.id,
          ),
          faded: false,
        ),
        theme: AuroraThemeData.light(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pay Internet bill (2,000)'), findsOneWidget);
    expect(find.text('Rs 2,000'), findsNothing);
  });

  testWidgets('spending list rows and heading total use money green', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final MoneyTransaction tx = await env.money.addTransaction(
      day: '2026-12-24',
      kind: 'expense',
      amountMinor: 45000,
      categoryId: 'groceries',
      note: 'Groceries',
    );
    final TalkList list = TalkList(
      heading: 'Spent today, Rs 2,000',
      kind: TalkListKind.spending,
      day: '2026-12-24',
      rows: <TalkListRow>[
        TalkListRow(
          type: TalkListRowType.expense,
          id: tx.id,
          title: 'Groceries',
          right: 'Rs 450',
        ),
      ],
    );
    final TextEntry entry = TextEntry(
      id: 't-list',
      text: 'Spent today, Rs 2,000: Groceries Rs 450.',
      list: list,
    );
    final SemanticsHandle handle = tester.ensureSemantics();
    for (final (Brightness _, AuroraLook _, ThemeData theme, AuroraColors c)
        in _looks()) {
      await tester.pumpWidget(
        _app(env, TalkListCard(entry: entry), theme: theme),
      );
      await tester.pumpAndSettle();
      expect(_hasColour(tester, c.money), isTrue, reason: 'list money chip');
      expect(_hasTextColour(tester, c.moneyInk), isTrue, reason: 'list ink');
      expect(tester.takeException(), isNull);
    }
    final SemanticsNode row = tester.getSemantics(
      find.bySemanticsLabel('Groceries, Rs 450'),
    );
    expect('Rs 450'.allMatches(row.label).length, 1);
    final SemanticsNode heading = tester.getSemantics(
      find.bySemanticsLabel('Spent today, Rs 2,000'),
    );
    expect('Rs 2,000'.allMatches(heading.label).length, 1);
    handle.dispose();
  });
}
