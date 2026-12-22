/// One user journey through the whole app: the real assistant engine and the
/// real sentence parser on an in-memory database. Only the platform channels
/// (notifications, calendar, steps, voice, secure storage) are faked, and no
/// network is ever reached.
library;

import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/assistant/engine.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/shell/shell_screen.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/remote/support.dart';
import 'support.dart';

/// The fake environment, with the real assistant engine in place of the
/// quiet one. The engine has no key saved, so it uses the built-in parser.
ShellEnv _journeyEnv(Env data) {
  final ShellEnv base = buildShellEnv(data);
  final AiTransport transport = transportFor(
    MockClient((request) async {
      throw StateError('no network in the journey: ${request.url}');
    }),
  );
  final RemoteAgent remote = RemoteAgent(
    vault: KeyVault(store: MemorySecretStore(), transport: transport),
    transport: transport,
  );
  final AssistantEngine engine = AssistantEngine(
    db: data.db,
    ctx: data.ctx,
    remote: remote,
    settings: SettingsRepository(data.db, data.ctx),
    chat: ChatRepository(data.db, data.ctx),
    tasks: TaskRepository(data.db, data.ctx),
    habits: HabitRepository(data.db, data.ctx),
    food: FoodRepository(data.db, data.ctx),
    money: MoneyRepository(
      data.db,
      data.ctx,
      SettingsRepository(data.db, data.ctx),
    ),
    calendar: CalendarRepository(data.db, data.ctx),
    memory: MemoryRepository(data.db, data.ctx),
    history: HistoryRepository(data.db, data.ctx),
    groups: GroupRepository(data.db, data.ctx),
  );
  return ShellEnv(
    db: base.db,
    clock: base.clock,
    services: base.services,
    keys: base.keys,
    voice: base.voice,
    assistant: engine,
    updates: base.updates,
    calendars: base.calendars,
    reminders: base.reminders,
    data: base.data,
  );
}

/// Walks the Welcome flow by tapping its buttons until the tabs show.
Future<void> _walkWelcome(WidgetTester tester) async {
  for (int i = 0; i < 10; i++) {
    final Finder next = find.byWidgetPredicate(
      (Widget w) =>
          w is Text &&
          const <String>{
            'Get started',
            'Continue',
            'Start my day',
          }.contains(w.data),
    );
    if (next.evaluate().isEmpty) return;
    await tester.tap(next.first);
    await settle(tester);
  }
}

/// Types a sentence into the Talk field and submits it, as the user would.
Future<void> _say(WidgetTester tester, String sentence) async {
  await tester.enterText(find.byType(EditableText).first, sentence);
  tester.testTextInput.receiveAction(TextInputAction.done);
  await flush(tester);
}

void main() {
  testWidgets('a journey from Welcome through the features and back', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    final ShellEnv env = _journeyEnv(data);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => env.dispose());
    });

    // First start: Welcome, then the tabs. Welcome is never shown again.
    await tester.pumpWidget(
      AuroraBoot(opener: () async => env, router: buildAuroraRouter()),
    );
    await flush(tester);
    expect(find.text('Get started'), findsOneWidget);
    await _walkWelcome(tester);
    expect(find.byType(ShellScreen), findsOneWidget);

    // "remind me to pay rent on friday at 9": the card, then the task.
    tester
        .widget<TodayPage>(find.byType(TodayPage, skipOffstage: false))
        .onOpenTalk!();
    await flush(tester);
    expect(find.byType(TalkPage), findsOneWidget, reason: 'Talk opens');
    await _say(tester, 'remind me to pay rent on friday at 9');
    expect(find.text('Reminder set'), findsOneWidget);
    expect(find.textContaining('Pay rent'), findsWidgets);

    tester
        .widget<TodayPage>(find.byType(TodayPage, skipOffstage: false))
        .onOpenAgenda!();
    await flush(tester);
    expect(find.textContaining('Pay rent'), findsWidgets);
    await tester.binding.handlePopRoute();
    await flush(tester);

    // Undo takes the task back out of the Agenda.
    await tester.tap(find.text('Undo').first);
    await flush(tester);
    tester
        .widget<TodayPage>(find.byType(TodayPage, skipOffstage: false))
        .onOpenAgenda!();
    await flush(tester);
    expect(find.textContaining('Pay rent'), findsNothing);
    await tester.binding.handlePopRoute();
    await flush(tester);

    // Money: "spent 200 on taxi" shows on the Money tab.
    await _say(tester, 'spent 200 on taxi');
    await tester.binding.handlePopRoute();
    await flush(tester);
    await tester.tap(find.text('Money').first);
    await flush(tester);
    expect(find.textContaining('taxi'), findsWidgets);

    // Food: "ate 2 momos" shows on the Food tab.
    GoRouter.of(tester.element(find.byType(ShellScreen))).push('/talk');
    await flush(tester);
    await _say(tester, 'ate 2 momos');
    expect(find.text('Meal added'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await flush(tester);
    await tester.tap(find.text('Food').first);
    await flush(tester);
    expect(find.textContaining('momo'), findsWidgets);

    // Habits: "every day drink 8 glasses of water" shows on Habits.
    GoRouter.of(tester.element(find.byType(ShellScreen))).push('/talk');
    await flush(tester);
    await _say(tester, 'every day drink 8 glasses of water');
    await tester.binding.handlePopRoute();
    await flush(tester);
    GoRouter.of(tester.element(find.byType(ShellScreen))).push('/habits');
    await flush(tester);
    expect(find.text('Drink water'), findsOneWidget);
    expect(find.text('0 / 8 glasses'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await flush(tester);

    // Dark mode from the theme setting, at once.
    await tester.runAsync(() => data.settings.setString('theme', 'dark'));
    await flush(tester);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );

    // Delete everything returns to Welcome.
    await tester.runAsync(() => env.data.deleteEverything());
    await flush(tester);
    expect(find.text('Get started'), findsOneWidget);
    final bool done = (await tester.runAsync(
      () => data.settings.getBool(ShellKeys.welcomeDone),
    ))!;
    expect(done, isFalse);
  });
}
