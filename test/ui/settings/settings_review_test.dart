import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

/// A [DataPort] that counts delete calls and can hold the first one open,
/// so a test can prove the erase sheet cannot be started twice.
class _FakeDataPort implements DataPort {
  int deleteCalls = 0;
  Completer<bool>? gate;

  @override
  bool get isAvailable => true;

  @override
  Future<ExportOutcome> exportFile() async => ExportOutcome.saved;

  @override
  Future<String?> pickCopy() async => null;

  @override
  RestorePreview previewCopy(String json) =>
      throw const RestoreException(RestoreProblem.damaged);

  @override
  Future<void> putBack(String json) async {}

  @override
  Future<bool> deleteEverything() async {
    deleteCalls++;
    await gate?.future;
    return true;
  }
}

/// A [KeyStore] that accepts any well-formed key.
class _FakeKeyStore implements KeyStore {
  final Map<String, String> keys = <String, String>{};

  @override
  List<KeyProviderInfo> get providers => keyProviderCatalog;

  @override
  Future<Map<String, String>> savedKeys() async => Map<String, String>.of(keys);

  @override
  Future<KeySaveResult> save(String providerId, String key) async {
    final String last4 = key.substring(key.length - 4);
    keys[providerId] = last4;
    return KeySaved(last4);
  }

  @override
  Future<void> remove(String providerId) async {
    keys.remove(providerId);
  }

  @override
  Future<bool> test(String providerId) async => keys.containsKey(providerId);
}

Widget _app(Env env, Widget home, {DataPort? dataPort, KeyStore? keyStore}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      if (dataPort != null) dataPortProvider.overrideWithValue(dataPort),
      if (keyStore != null) keyStoreProvider.overrideWithValue(keyStore),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AuroraThemeData.light(),
      home: Scaffold(body: home),
    ),
  );
}

Future<void> _pumpPane(
  WidgetTester tester,
  Env env,
  String pane, {
  DataPort? dataPort,
  KeyStore? keyStore,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      env,
      // A fresh key per pump: pumpWidget keeps the old State otherwise, so
      // initialPane would be ignored when the same page is pumped again.
      SettingsPage(key: UniqueKey(), initialPane: pane),
      dataPort: dataPort,
      keyStore: keyStore,
    ),
  );
  await tester.pumpAndSettle();
}

/// Ages past the toast's five seconds so no SnackBar timer is pending when
/// the test ends.
Future<void> _toastGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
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
  group('Undo', () {
    testWidgets('memory Undo still works while change tracking is off', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      await env.settings.setBool(SettingKeys.trackChanges, false);

      await _pumpPane(tester, env, 'mem');
      await _scrollTo(tester, find.text('+ Add'));
      await tester.tap(find.text('+ Add'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'I run on Tuesdays');
      await tester.pump();
      await tester.tap(find.text('Remember'));
      await _flush(tester);
      await tester.pumpAndSettle();

      expect(find.textContaining("I'll remember that"), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await _flush(tester);
      await tester.pumpAndSettle();

      final List<MemoryFact> facts = (await tester.runAsync(
        () => env.memory.watchFacts().first,
      ))!;
      expect(facts, isEmpty);
      await _toastGone(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('forgetting a fact still undoes after the sheet closed', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final MemorySaved saved = (await env.memory.add(
        text: 'I take the bus at 8',
        topic: MemoryTopics.routine,
      )) as MemorySaved;

      await _pumpPane(tester, env, 'mem');
      await _scrollTo(tester, find.text('I take the bus at 8'));
      await tester.tap(find.text('I take the bus at 8'));
      await tester.pumpAndSettle();
      expect(find.text('Change this memory'), findsOneWidget);

      await tester.tap(find.text('Forget this'));
      await _flush(tester);
      await tester.pumpAndSettle();

      // The sheet is gone; the toast's Undo still restores the fact.
      expect(find.text('Change this memory'), findsNothing);
      expect(find.text('Forgotten'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await _flush(tester);
      await tester.pumpAndSettle();

      final List<MemoryFact> facts = (await tester.runAsync(
        () => env.memory.watchFacts().first,
      ))!;
      expect(facts.map((MemoryFact f) => f.id), contains(saved.fact.id));
      await _toastGone(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Delete everything', () {
    testWidgets('says what goes and what stays, needs DELETE typed', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final _FakeDataPort port = _FakeDataPort()..gate = Completer<bool>();

      await _pumpPane(tester, env, 'data', dataPort: port);
      await _scrollTo(tester, find.text('Delete'));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Delete everything?'), findsOneWidget);
      expect(
        find.textContaining('tasks, habits, meals, money'),
        findsOneWidget,
      );
      expect(find.textContaining('memories'), findsOneWidget);
      expect(
        find.textContaining('Events stay in your calendars'),
        findsOneWidget,
      );

      // First tap only arms the sheet; nothing is typed yet.
      await tester.tap(
        find.widgetWithText(AuroraPillButton, 'Delete everything'),
      );
      await tester.pump();
      expect(find.text('Type DELETE to confirm'), findsOneWidget);
      expect(port.deleteCalls, 0);

      // A wrong word keeps the button disabled.
      await tester.enterText(find.byType(TextField), 'DELET');
      await tester.pump();
      AuroraPillButton button = tester.widget<AuroraPillButton>(
        find.widgetWithText(AuroraPillButton, 'Delete everything'),
      );
      expect(button.onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'DELETE');
      await tester.pump();
      button = tester.widget<AuroraPillButton>(
        find.widgetWithText(AuroraPillButton, 'Delete everything'),
      );
      expect(button.onPressed, isNotNull);

      port.gate!.complete(true);
      await tester.tap(
        find.widgetWithText(AuroraPillButton, 'Delete everything'),
      );
      await tester.pumpAndSettle();
      expect(port.deleteCalls, 1);
      expect(find.text('Everything deleted'), findsOneWidget);
      await _toastGone(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('cannot be started twice', (WidgetTester tester) async {
      final Env env = Env();
      addTearDown(env.close);
      final _FakeDataPort port = _FakeDataPort()..gate = Completer<bool>();

      await _pumpPane(tester, env, 'data', dataPort: port);
      await _scrollTo(tester, find.text('Delete'));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.widgetWithText(AuroraPillButton, 'Delete everything'),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'DELETE');
      await tester.pump();

      await tester.tap(
        find.widgetWithText(AuroraPillButton, 'Delete everything'),
      );
      await tester.pump();
      // The delete is in flight: the button is disabled and labelled.
      expect(find.text('Deleting…'), findsOneWidget);
      await tester.tap(find.text('Deleting…'), warnIfMissed: false);
      await tester.pump();
      expect(port.deleteCalls, 1);

      port.gate!.complete(true);
      await tester.pumpAndSettle();
      expect(port.deleteCalls, 1);
      await _toastGone(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Keys', () {
    testWidgets('the key field is hidden from autofill and screen readers', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      const String key = 'sk-ant-api03-abcdefghijklmnop';

      await _pumpPane(tester, env, 'keys', keyStore: _FakeKeyStore());
      await tester.tap(find.text('AI agent'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Claude'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, key);
      await tester.pump();

      final TextField field = tester.widget<TextField>(find.byType(TextField));
      expect(field.obscureText, isTrue);
      expect(field.autofillHints, isEmpty);
      expect(field.enableSuggestions, isFalse);
      expect(field.autocorrect, isFalse);

      // The semantics of the field never carry the key text.
      final node = tester.getSemantics(find.byType(TextField));
      final data = node.getSemanticsData();
      expect(data.value, isNot(contains(key)));
      expect(data.value, isNot(contains('sk-ant-api03')));
      expect(data.label, isNot(contains(key)));
      expect(tester.takeException(), isNull);
    });

    testWidgets('pasted key text is cleared from the sheet state on close', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final _FakeKeyStore store = _FakeKeyStore();
      const String key = 'sk-ant-api03-abcdefghijklmnop';

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'Clipboard.getData') {
            return <String, dynamic>{'text': key};
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      await _pumpPane(tester, env, 'keys', keyStore: store);
      await tester.tap(find.text('AI agent'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Claude'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Paste'));
      await tester.pumpAndSettle();

      final TextField field = tester.widget<TextField>(find.byType(TextField));
      final TextEditingController controller = field.controller!;
      expect(controller.text, key);

      // Closing the sheet clears the pasted text from its own state.
      // Two nodes carry the label (the clipper and the button); the button is
      // the inner one.
      await tester.tap(find.bySemanticsLabel('Close').last);
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
      expect(find.textContaining(key), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Time steppers', () {
    testWidgets('quiet hours wrap over midnight and goals stop at their '
        'step floor', (WidgetTester tester) async {
      final Env env = Env();
      addTearDown(env.close);
      // Put both quiet-hour ends near midnight and a goal at its floor.
      await env.settings.setInt(SettingKeys.quietFromMinutes, 0);
      await env.settings.setInt(SettingKeys.quietToMinutes, 1410);
      await env.settings.setInt(SettingKeys.proteinGoalG, 5);

      await _pumpPane(tester, env, 'reminders');

      // From 12:00 am, one step back wraps to 11:30 pm.
      expect(find.text('12:00 am'), findsWidgets);
      await tester.tap(find.bySemanticsLabel('Less, From'));
      await tester.pumpAndSettle();
      expect(await env.settings.getInt(SettingKeys.quietFromMinutes), 1410);
      expect(find.text('11:30 pm'), findsWidgets);

      // Until 11:30 pm, one step forward wraps to 12:00 am.
      await tester.tap(find.bySemanticsLabel('More, Until'));
      await tester.pumpAndSettle();
      expect(await env.settings.getInt(SettingKeys.quietToMinutes), 0);
      expect(find.text('12:00 am'), findsWidgets);

      // The default-reminder stepper wraps the same way.
      await env.settings.setInt(SettingKeys.defaultReminderMinutes, 0);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Less, If you give no time'));
      await tester.pumpAndSettle();
      expect(
        await env.settings.getInt(SettingKeys.defaultReminderMinutes),
        1410,
      );
      await _toastGone(tester);

      // Goals: the floor is the step size; one step up still works.
      await _pumpPane(tester, env, 'goals');
      await tester.tap(find.bySemanticsLabel('Less, Protein'));
      await tester.pumpAndSettle();
      expect(await env.settings.getInt(SettingKeys.proteinGoalG), 5);
      await tester.tap(find.bySemanticsLabel('More, Protein'));
      await tester.pumpAndSettle();
      expect(await env.settings.getInt(SettingKeys.proteinGoalG), 10);
      expect(tester.takeException(), isNull);
    });
  });
}
