import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/settings/settings_page.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

final class _ExportPort implements DataPort {
  _ExportPort(this.outcome, {this.isAvailable = true});

  final ExportOutcome outcome;
  @override
  final bool isAvailable;

  @override
  Future<ExportOutcome> exportFile() async => outcome;

  @override
  Future<String?> pickCopy() async => null;

  @override
  RestorePreview previewCopy(String json) =>
      throw const RestoreException(RestoreProblem.damaged);

  @override
  Future<void> putBack(String json) async {}

  @override
  Future<bool> deleteEverything() async => false;
}

Future<void> _pump(WidgetTester tester, Env env, DataPort port) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        appClockProvider.overrideWithValue(env.ctx),
        dataPortProvider.overrideWithValue(port),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AuroraThemeData.light(),
        home: const Scaffold(body: SettingsPage(initialPane: 'data')),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _tapExport(WidgetTester tester) async {
  final Finder export = find.text('Export');
  await tester.ensureVisible(export);
  await tester.pump();
  await tester.tap(export);
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _toastGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('export saved shows the saved toast', (tester) async {
    final env = Env(now: DateTime.utc(2025, 12, 22, 9));
    addTearDown(env.close);
    await _pump(tester, env, _ExportPort(ExportOutcome.saved));
    await _tapExport(tester);
    expect(find.text('Export saved.'), findsOneWidget);
    await _toastGone(tester);
  });

  testWidgets('closing the share sheet says nothing was exported', (
    tester,
  ) async {
    final env = Env(now: DateTime.utc(2025, 12, 22, 9));
    addTearDown(env.close);
    await _pump(tester, env, _ExportPort(ExportOutcome.closed));
    await _tapExport(tester);
    expect(find.text('Nothing was exported.'), findsOneWidget);
    await _toastGone(tester);
  });

  testWidgets('a failed export shows the retry toast', (tester) async {
    final env = Env(now: DateTime.utc(2025, 12, 22, 9));
    addTearDown(env.close);
    await _pump(tester, env, _ExportPort(ExportOutcome.failed));
    await _tapExport(tester);
    expect(find.text("Couldn't export. Try again."), findsOneWidget);
    await _toastGone(tester);
  });

  testWidgets('an unavailable port keeps the old export message', (
    tester,
  ) async {
    final env = Env(now: DateTime.utc(2025, 12, 22, 9));
    addTearDown(env.close);
    await _pump(
      tester,
      env,
      _ExportPort(ExportOutcome.failed, isAvailable: false),
    );
    await _tapExport(tester);
    expect(find.text("Exporting isn't available yet."), findsOneWidget);
    await _toastGone(tester);
  });
}
