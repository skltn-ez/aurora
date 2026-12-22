import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:aurora/shell/ports/key_store_port.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/shell/shell_screen.dart';
import 'package:aurora/shell/shell_tab.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// A task on 22 Dec 2025 at 10:00, with a reminder 10 minutes before.
Future<Task> _makeTask(Env data, String title) => data.tasks.createTask(
  title: title,
  day: '2025-12-22',
  timeMinutes: 600,
  reminderLeadMinutes: 10,
);

/// Mounts the app over [env], past the Welcome flow.
Future<void> _mount(WidgetTester tester, ShellEnv env, Env data) async {
  await tester.runAsync(
    () => data.settings.setBool(ShellKeys.welcomeDone, true),
  );
  await tester.pumpWidget(
    AuroraBoot(opener: () async => env, router: buildAuroraRouter()),
  );
  await flush(tester);
}

void _teardown(WidgetTester tester, Env data) {
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => data.close());
  });
}

/// The text of a field that shows [text], as an editable.
Finder _fieldWith(String text) => find.byWidgetPredicate(
  (Widget w) => w is EditableText && w.controller.text == text,
);

/// A tap on a reminder notification, as the phone delivers it.
void _tapNotification(ShellEnv env, String payload) {
  env.services.reminders.handleNotificationResponse(
    NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotification,
      payload: payload,
    ),
  );
}

void main() {
  group('cards and targets', () {
    testWidgets('editing a card whose task was deleted shows a toast', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      final ShellEnv env = buildShellEnv(data);
      await _mount(tester, env, data);

      tester.widget<TodayPage>(find.byType(TodayPage)).onOpenTalk!();
      await flush(tester);
      tester.widget<TalkPage>(find.byType(TalkPage)).onEdit!(
        const CardEntry(
          id: 'c1',
          kind: CardKind.task,
          state: CardState.added,
          label: 'Reminder set',
          title: 'Gone',
          targetId: 'no-such-task',
          canEdit: true,
        ),
      );
      await flush(tester);

      expect(find.text('That task no longer exists.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('editing a card whose task exists opens that task', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      final ShellEnv env = buildShellEnv(data);
      final Task task = (await tester.runAsync(
        () => _makeTask(data, 'Pay the electricity'),
      ))!;
      await _mount(tester, env, data);

      tester.widget<TodayPage>(find.byType(TodayPage)).onOpenTalk!();
      await flush(tester);
      tester.widget<TalkPage>(find.byType(TalkPage)).onEdit!(
        CardEntry(
          id: 'c2',
          kind: CardKind.task,
          state: CardState.added,
          label: 'Reminder set',
          title: 'Pay the electricity',
          targetId: task.id,
          canEdit: true,
        ),
      );
      await flush(tester);

      expect(_fieldWith('Pay the electricity'), findsOneWidget);
      expect(find.text('That task no longer exists.'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('reminder taps', () {
    testWidgets('a tap that launched the app opens its task', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      final FakeGateway gateway = FakeGateway();
      final ShellEnv env = buildShellEnv(data, gateway: gateway);
      final Task task = (await tester.runAsync(
        () => _makeTask(data, 'Call the dentist'),
      ))!;
      // Plan the reminder once, to get the exact payload the phone holds.
      await tester.runAsync(() => env.services.syncReminders());
      final String payload = gateway.scheduled.first.payload;
      expect(payload, contains(task.id));

      // The tap arrives before the app is on screen: it must be kept.
      _tapNotification(env, payload);
      await _mount(tester, env, data);

      expect(_fieldWith('Call the dentist'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tap for a task that was deleted shows a toast', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      final FakeGateway gateway = FakeGateway();
      final ShellEnv env = buildShellEnv(data, gateway: gateway);
      final Task task = (await tester.runAsync(
        () => _makeTask(data, 'Water the plants'),
      ))!;
      await tester.runAsync(() => env.services.syncReminders());
      final String payload = gateway.scheduled.first.payload;
      await tester.runAsync(
        () => (data.db.delete(
          data.db.tasks,
        )..where((t) => t.id.equals(task.id))).go(),
      );

      _tapNotification(env, payload);
      await _mount(tester, env, data);
      // The lookup is a real database read, so wait in real time for the toast.
      await waitFor(tester, find.text('That task no longer exists.'));

      expect(find.text('That task no longer exists.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('services', () {
    testWidgets('a failing update check is reported and the app still opens', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      final List<String> failures = <String>[];
      final ShellEnv env = buildShellEnv(
        data,
        onError: (String where, Object error) => failures.add(where),
      );
      await _mount(tester, env, data);

      expect(failures, contains('updates'));
      expect(find.byType(TodayPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('the first planned reminder asks for notifications, once', () async {
      final Env data = shellEnvData();
      addTearDown(data.close);
      final FakePermissions perms = FakePermissions();
      final ShellEnv env = buildShellEnv(data, permissions: perms);
      await _makeTask(data, 'Renew the passport');

      await env.services.syncReminders();
      await env.services.syncReminders();

      expect(perms.notificationAsks, 1);
    });

    test('calendar sync runs at most every 5 minutes on resume', () async {
      final Env data = shellEnvData();
      addTearDown(data.close);
      final ShellEnv env = buildShellEnv(data);
      await data.settings.setString(ShellKeys.calendarConnected, 'phone');

      expect(await env.services.syncCalendar(), isTrue);
      expect(await env.services.syncCalendar(), isFalse);

      data.clock.advance(const Duration(minutes: 6));
      expect(await env.services.syncCalendar(), isTrue);
    });

    test('calendar sync does nothing until a calendar is connected', () async {
      final Env data = shellEnvData();
      addTearDown(data.close);
      final ShellEnv env = buildShellEnv(data);

      expect(await env.services.syncCalendar(force: true), isFalse);
    });
  });

  group('settings ports', () {
    testWidgets('changing the theme setting applies at once', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      await _mount(tester, buildShellEnv(data), data);

      final MaterialApp before = tester.widget(find.byType(MaterialApp));
      expect(before.themeMode, ThemeMode.system);

      await tester.runAsync(() => data.settings.setString('theme', 'dark'));
      await flush(tester);

      final MaterialApp after = tester.widget(find.byType(MaterialApp));
      expect(after.themeMode, ThemeMode.dark);
    });

    testWidgets('Delete everything clears the data and starts at Welcome', (
      WidgetTester tester,
    ) async {
      useTallPhone(tester);
      final Env data = shellEnvData();
      _teardown(tester, data);
      final MemoryKeys keys = MemoryKeys()..saved['claude'] = 'k3y4';
      final ShellEnv env = buildShellEnv(data, keys: keys);
      await tester.runAsync(() => _makeTask(data, 'Soon gone'));
      await _mount(tester, env, data);
      expect(find.byType(ShellScreen), findsOneWidget);

      final bool erased = (await tester.runAsync(
        () => env.data.deleteEverything(),
      ))!;
      await flush(tester);

      expect(erased, isTrue);
      expect(keys.saved, isEmpty);
      final List<Task> left = (await tester.runAsync(
        () => data.db.select(data.db.tasks).get(),
      ))!;
      expect(left, isEmpty);
      expect(find.text('Get started'), findsOneWidget);
      expect(find.byType(ShellScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('a key that is refused is never kept or echoed', () async {
      final AuroraKeyStore store = AuroraKeyStore(memoryVault());

      final KeySaveResult saved = await store.save('claude', 'short');
      expect(saved, isA<KeyRejected>());
      expect((saved as KeyRejected).message, isNot(contains('short')));
      expect(await store.savedKeys(), isEmpty);
    });

    test('voice-only services say they cannot keep a key yet', () async {
      final AuroraKeyStore store = AuroraKeyStore(memoryVault());

      final KeySaveResult result = await store.save('eleven', 'a' * 32);
      expect(result, isA<KeyRejected>());
      expect(await store.test('eleven'), isFalse);
    });
  });

  group('tab order', () {
    testWidgets('the tab index is only ever one of the four dock tabs', (
      WidgetTester tester,
    ) async {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final ShellTab notifier = container.read(shellTabProvider.notifier);
      notifier.select(9);
      expect(container.read(shellTabProvider), ShellTabIndex.today);
      notifier.select(ShellTabIndex.money);
      expect(container.read(shellTabProvider), ShellTabIndex.money);
    });
  });
}
