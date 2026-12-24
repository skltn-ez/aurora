import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

/// A [DataPort] whose pick, preview and put-back are scripted by each test.
final class _FakeDataPort implements DataPort {
  Future<String?> Function() onPick = () async => null;
  RestorePreview Function(String json) onPreview = (String _) =>
      throw const RestoreException(RestoreProblem.damaged);
  Future<void> Function(String json) onPutBack = (String _) async {};

  int pickCalls = 0;
  int previewCalls = 0;
  int putBackCalls = 0;
  final List<String> restored = <String>[];

  @override
  bool get isAvailable => true;

  @override
  Future<ExportOutcome> exportFile() async => ExportOutcome.saved;

  @override
  Future<String?> pickCopy() {
    pickCalls++;
    return onPick();
  }

  @override
  RestorePreview previewCopy(String json) {
    previewCalls++;
    return onPreview(json);
  }

  @override
  Future<void> putBack(String json) {
    putBackCalls++;
    restored.add(json);
    return onPutBack(json);
  }

  @override
  Future<bool> deleteEverything() async => false;
}

RestorePreview _preview({
  DateTime? exportedAtUtc,
  int tasks = 12,
  int habits = 3,
  int meals = 20,
  int transactions = 40,
}) => RestorePreview(
  exportedAtUtc: exportedAtUtc,
  tasks: tasks,
  habits: habits,
  meals: meals,
  transactions: transactions,
);

Widget _app(
  Env env,
  DataPort port, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      dataPortProvider.overrideWithValue(port),
    ],
    child: MaterialApp(
      key: UniqueKey(),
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
      home: Scaffold(
        body: SettingsPage(key: UniqueKey(), initialPane: 'data'),
      ),
    ),
  );
}

Future<void> _pumpData(
  WidgetTester tester,
  Env env,
  DataPort port, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(env, port, brightness: brightness, textScale: textScale),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapChoose(WidgetTester tester) async {
  final Finder choose = find.text('Choose');
  await tester.scrollUntilVisible(
    choose,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(choose);
  await tester.pumpAndSettle();
  await tester.tap(choose);
  await tester.pump();
}

/// Ages past the toast's five seconds so no SnackBar timer is pending.
Future<void> _toastGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('closing the picker changes nothing', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final _FakeDataPort port = _FakeDataPort()..onPick = () async => null;

    await _pumpData(tester, env, port);
    await _tapChoose(tester);
    await tester.pumpAndSettle();

    expect(port.pickCalls, 1);
    expect(port.previewCalls, 0);
    expect(port.putBackCalls, 0);
    expect(find.text('Put this copy back?'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  const Map<RestoreProblem, String> problemMessages = <RestoreProblem, String>{
    RestoreProblem.notAurora: "That file isn't an Aurora copy.",
    RestoreProblem.newerVersion:
        'That copy comes from a newer Aurora. Update first.',
    RestoreProblem.damaged: 'That copy is damaged. Nothing was changed.',
  };

  for (final MapEntry<RestoreProblem, String> entry
      in problemMessages.entries) {
    testWidgets('${entry.key.name} shows its message', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final _FakeDataPort port = _FakeDataPort()
        ..onPick = () async {
          return '{"app":"aurora"}';
        }
        ..onPreview = (String _) => throw RestoreException(entry.key);

      await _pumpData(tester, env, port);
      await _tapChoose(tester);
      await tester.pumpAndSettle();

      expect(port.pickCalls, 1);
      expect(port.previewCalls, 1);
      expect(port.putBackCalls, 0);
      expect(find.text(entry.value), findsOneWidget);
      expect(find.text('Put this copy back?'), findsNothing);
      await _toastGone(tester);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a pick problem shows its message', (WidgetTester tester) async {
    final Env env = Env();
    addTearDown(env.close);
    final _FakeDataPort port = _FakeDataPort()
      ..onPick = () async =>
          throw const RestoreException(RestoreProblem.notAurora);

    await _pumpData(tester, env, port);
    await _tapChoose(tester);
    await tester.pumpAndSettle();

    expect(port.pickCalls, 1);
    expect(port.previewCalls, 0);
    expect(find.text("That file isn't an Aurora copy."), findsOneWidget);
    await _toastGone(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preview text shows the date, counts and warning', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final _FakeDataPort port = _FakeDataPort()
      ..onPick = () async {
        return '{"app":"aurora"}';
      }
      ..onPreview = (String _) => _preview(
        exportedAtUtc: DateTime(2026, 12, 24, 12),
        tasks: 12,
        habits: 3,
        meals: 20,
        transactions: 40,
      );

    await _pumpData(tester, env, port);
    await _tapChoose(tester);
    await tester.pumpAndSettle();

    expect(find.text('Put this copy back?'), findsOneWidget);
    expect(find.text('Made on Thursday, 24 December'), findsOneWidget);
    expect(
      find.text('12 tasks, 3 habits, 20 meals and 40 money entries'),
      findsOneWidget,
    );
    expect(
      find.text(
        "Everything in Aurora now is replaced. This can't be undone. "
        'Export a copy first if you want to keep it.',
      ),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(AuroraPillButton, 'Put it back'),
      findsOneWidget,
    );
    expect(find.widgetWithText(AuroraPillButton, 'Cancel'), findsOneWidget);
    expect(port.previewCalls, 1);
    expect(port.putBackCalls, 0);

    await tester.tap(find.widgetWithText(AuroraPillButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Put this copy back?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel changes nothing and unknown date is left out', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final _FakeDataPort port = _FakeDataPort()
      ..onPick = () async {
        return '{"app":"aurora"}';
      }
      ..onPreview = (String _) => _preview(exportedAtUtc: null);

    await _pumpData(tester, env, port);
    await _tapChoose(tester);
    await tester.pumpAndSettle();

    expect(find.text('Put this copy back?'), findsOneWidget);
    expect(find.textContaining('Made on'), findsNothing);
    await tester.tap(find.widgetWithText(AuroraPillButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Put this copy back?'), findsNothing);
    expect(port.putBackCalls, 0);
    expect(port.restored, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Put it back runs once on a double tap and locks the sheet', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final Completer<void> gate = Completer<void>();
    final _FakeDataPort port = _FakeDataPort()
      ..onPick = () async {
        return '{"app":"aurora"}';
      }
      ..onPreview = (String _) {
        return _preview(exportedAtUtc: null);
      }
      ..onPutBack = (String _) => gate.future;

    await _pumpData(tester, env, port);
    await _tapChoose(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(AuroraPillButton, 'Put it back'));
    await tester.pump();
    expect(port.putBackCalls, 1);
    expect(port.restored, <String>['{"app":"aurora"}']);

    expect(
      tester
          .widget<AuroraPillButton>(
            find.widgetWithText(AuroraPillButton, 'Put it back'),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<AuroraPillButton>(
            find.widgetWithText(AuroraPillButton, 'Cancel'),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(
      find.widgetWithText(AuroraPillButton, 'Put it back'),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(port.putBackCalls, 1);

    // Neither back nor Cancel can close the sheet while it works.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Put this copy back?'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(port.putBackCalls, 1);
    expect(find.text('Put this copy back?'), findsNothing);
    expect(find.text('Your copy is back.'), findsOneWidget);
    await _toastGone(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failing restore says nothing was changed', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final _FakeDataPort port = _FakeDataPort()
      ..onPick = () async {
        return '{"app":"aurora"}';
      }
      ..onPreview = (String _) {
        return _preview(exportedAtUtc: null);
      }
      ..onPutBack = (String _) async => throw StateError('disk full');

    await _pumpData(tester, env, port);
    await _tapChoose(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(AuroraPillButton, 'Put it back'));
    await tester.pumpAndSettle();

    expect(port.putBackCalls, 1);
    expect(find.text('Put this copy back?'), findsNothing);
    expect(find.text('Your copy is back.'), findsNothing);
    expect(
      find.text("Couldn't put the copy back. Nothing was changed."),
      findsOneWidget,
    );
    await _toastGone(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits 360x640 at 200% text without overflow', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final _FakeDataPort port = _FakeDataPort()
      ..onPick = () async {
        return '{"app":"aurora"}';
      }
      ..onPreview = (String _) => _preview(
        exportedAtUtc: DateTime(2026, 12, 24, 12),
        tasks: 1234,
        habits: 56,
        meals: 789,
        transactions: 1000,
      );

    await _pumpData(
      tester,
      env,
      port,
      textScale: 2,
      size: const Size(360, 640),
    );
    await _tapChoose(tester);
    await tester.pumpAndSettle();

    expect(find.text('Put this copy back?'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final Finder scrollable = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Cancel'),
      80,
      scrollable: scrollable,
    );
    await tester.ensureVisible(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Put this copy back?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the page while picking does nothing', (
    WidgetTester tester,
  ) async {
    final Env env = Env();
    addTearDown(env.close);
    final Completer<String?> picker = Completer<String?>();
    final _FakeDataPort port = _FakeDataPort()..onPick = () => picker.future;

    await _pumpData(tester, env, port);
    await _tapChoose(tester);
    expect(port.pickCalls, 1);

    await tester.pumpWidget(const SizedBox());
    picker.complete('{"app":"aurora"}');
    await tester.pump(const Duration(milliseconds: 50));

    expect(port.previewCalls, 0);
    expect(port.putBackCalls, 0);
    expect(tester.takeException(), isNull);
  });
}
