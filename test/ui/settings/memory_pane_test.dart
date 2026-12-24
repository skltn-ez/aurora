import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

Widget _app(Env env, Widget home, {ThemeData? theme}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme ?? AuroraThemeData.light(),
      home: Scaffold(body: home),
    ),
  );
}

Future<void> _pumpMemory(WidgetTester tester, Env env) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(env, const SettingsPage(initialPane: 'mem')));
  await tester.pumpAndSettle();
}

/// Lets a tracked write finish without fast-forwarding past the toast.
Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

/// Ages past the toast's five seconds so no SnackBar timer is pending when
/// the test ends.
Future<void> _toastGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the pane shows facts grouped with where they came from', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await env.memory.add(
      text: "I don't eat meat",
      topic: MemoryTopics.food,
      sourceDetail: 'You told me this morning',
    );

    await _pumpMemory(tester, env);

    expect(find.text('What I know about you'), findsOneWidget);
    expect(find.text("I don't eat meat"), findsOneWidget);
    await _scrollTo(tester, find.text('Food'));
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('You told me this morning'), findsOneWidget);
    expect(find.text('Use memory'), findsOneWidget);
    expect(
      find.textContaining('the ones I need go to the AI service'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('adding a memory through the sheet saves it with Undo', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await _pumpMemory(tester, env);

    await _scrollTo(tester, find.text('+ Add'));
    await tester.tap(find.text('+ Add'));
    await tester.pumpAndSettle();
    expect(find.text('Add a memory'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'I run on Tuesdays');
    await tester.pump();
    await tester.tap(find.text('Remember'));
    await _flush(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining("I'll remember that"), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('I run on Tuesdays'), findsOneWidget);
    final List<MemoryFact> facts = (await tester.runAsync(
      () => env.memory.watchFacts().first,
    ))!;
    expect(
      facts.map((MemoryFact f) => f.content),
      contains('I run on Tuesdays'),
    );
    await _toastGone(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('secret-looking text is refused and never repeated', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await _pumpMemory(tester, env);

    await _scrollTo(tester, find.text('+ Add'));
    await tester.tap(find.text('+ Add'));
    await tester.pumpAndSettle();

    const String secret = 'my password is hunter2';
    await tester.enterText(find.byType(TextField).first, secret);
    await tester.pump();
    await tester.tap(find.text('Remember'));
    await tester.pumpAndSettle();

    expect(find.textContaining("don't keep passwords"), findsOneWidget);
    // The refusal never repeats what was typed.
    expect(find.textContaining('hunter2'), findsNothing);
    final List<MemoryFact> facts = (await tester.runAsync(
      () => env.memory.watchFacts().first,
    ))!;
    expect(facts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting a fact toasts Undo and Undo restores it', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final MemorySaved saved = (await env.memory.add(
      text: 'I take the bus at 8',
      topic: MemoryTopics.routine,
    )) as MemorySaved;

    await _pumpMemory(tester, env);
    await _scrollTo(tester, find.text('I take the bus at 8'));
    await tester.tap(find.text('I take the bus at 8'));
    await tester.pumpAndSettle();
    expect(find.text('Change this memory'), findsOneWidget);

    await tester.tap(find.text('Forget this'));
    await _flush(tester);
    await tester.pumpAndSettle();

    expect(find.text('Forgotten'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('I take the bus at 8'), findsNothing);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    await tester.pumpAndSettle();

    final List<MemoryFact> facts = (await tester.runAsync(
      () => env.memory.watchFacts().first,
    ))!;
    expect(facts.map((MemoryFact f) => f.id), contains(saved.fact.id));
    expect(find.text('I take the bus at 8'), findsWidgets);
    await _toastGone(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('forget everything asks first, then Undo restores', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await env.memory.add(text: 'Fact one', topic: MemoryTopics.routine);
    await env.memory.add(text: 'Fact two', topic: MemoryTopics.food);

    await _pumpMemory(tester, env);
    await _scrollTo(tester, find.text('Forget'));
    await tester.tap(find.text('Forget'));
    await tester.pumpAndSettle();

    expect(find.text('Forget everything?'), findsOneWidget);
    await tester.tap(
      find.widgetWithText(AuroraPillButton, 'Forget everything'),
    );
    await _flush(tester);
    await tester.pumpAndSettle();

    expect(find.text('Everything forgotten'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Fact one'), findsNothing);

    await tester.tap(find.text('Undo'));
    await _flush(tester);
    await tester.pumpAndSettle();

    final List<MemoryFact> facts = (await tester.runAsync(
      () => env.memory.watchFacts().first,
    ))!;
    expect(facts, hasLength(2));
    expect(find.text('Fact one'), findsWidgets);
    await _toastGone(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a noticed pattern asks and Remember saves it', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final MemoryResult result = await env.memory.propose(
      text: 'You plan big things on Sundays',
      topic: MemoryTopics.routine,
      sourceDetail: 'I noticed a pattern',
    );
    expect(result, isA<MemoryProposalReady>());

    await _pumpMemory(tester, env);

    expect(find.text('Should I remember this?'), findsOneWidget);
    expect(find.text('You plan big things on Sundays'), findsOneWidget);
    await tester.tap(find.text('Remember'));
    await _flush(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining("I'll remember that"), findsOneWidget);
    final List<MemoryFact> facts = (await tester.runAsync(
      () => env.memory.watchFacts().first,
    ))!;
    expect(
      facts.map((MemoryFact f) => f.content),
      contains('You plan big things on Sundays'),
    );
    await _toastGone(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('No, don\'t declines the noticed pattern', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    await env.memory.propose(
      text: 'You skip breakfast often',
      topic: MemoryTopics.food,
      sourceDetail: 'I noticed a pattern',
    );

    await _pumpMemory(tester, env);
    await tester.tap(find.text("No, don't"));
    await _flush(tester);
    await tester.pumpAndSettle();

    expect(find.text("I won't remember that"), findsOneWidget);
    expect(find.text('Should I remember this?'), findsNothing);
    expect(
      (await tester.runAsync(() => env.memory.watchFacts().first))!,
      isEmpty,
    );
    await _toastGone(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in dark the question uses the quiet pill colours', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final Env env = Env();
    addTearDown(env.close);
    await env.memory.propose(
      text: 'You skip breakfast often',
      topic: MemoryTopics.food,
      sourceDetail: 'I noticed a pattern',
    );
    await tester.pumpWidget(
      _app(
        env,
        const SettingsPage(initialPane: 'mem'),
        theme: AuroraThemeData.dark(look: AuroraLook.plum),
      ),
    );
    await tester.pumpAndSettle();
    final Container card = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('Should I remember this?'),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(
      (card.decoration! as BoxDecoration).color,
      AuroraLook.plum.colors(Brightness.dark).calmPill,
    );
  });
}
