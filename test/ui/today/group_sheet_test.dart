import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/today/agenda_data.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/today/group_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/helpers.dart';

class _ThrowingGroupRepository extends GroupRepository {
  _ThrowingGroupRepository(super.db, super.ctx);
  @override
  Future<TaskGroup> createGroup({
    required String name,
    required int color,
    String who = 'user',
  }) async {
    throw Exception('boom');
  }
}

Widget _app(Env env, Widget home, {GroupRepository? groups}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(env.db),
      appClockProvider.overrideWithValue(env.ctx),
      if (groups != null) groupRepositoryProvider.overrideWithValue(groups),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AuroraThemeData.light(),
      home: Scaffold(body: home),
    ),
  );
}

Future<void> _open(
  WidgetTester tester,
  Env env, {
  TaskGroup? existing,
  GroupRepository? groups,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      env,
      Builder(
        builder: (BuildContext context) => Center(
          child: TextButton(
            onPressed: () => showGroupSheet(context, existing: existing),
            child: const Text('open'),
          ),
        ),
      ),
      groups: groups,
    ),
  );
  await tester.pump();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('Group sheet', () {
    testWidgets('new group starts on next unused colour and validates name', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      await env.groups.createGroup(name: 'Work', color: kGroupColors.first.$2);

      await _open(tester, env);

      expect(find.text('New group'), findsOneWidget);
      expect(find.text('Give it a name first'), findsOneWidget);
      final AuroraPillButton btn = tester.widget<AuroraPillButton>(
        find.widgetWithText(AuroraPillButton, 'Give it a name first'),
      );
      expect(btn.onPressed, isNull);

      // Second colour is available (first used by Work) — Teal dot is present.
      expect(find.bySemanticsLabel('Teal'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'work');
      await tester.pump();
      expect(find.text('You already have work'), findsOneWidget);
      final AuroraPillButton taken = tester.widget<AuroraPillButton>(
        find.widgetWithText(AuroraPillButton, 'You already have work'),
      );
      expect(taken.onPressed, isNull);

      await tester.enterText(find.byType(TextField).first, 'Study');
      await tester.pump();
      expect(find.text('Add Study'), findsOneWidget);
    });

    testWidgets('creates a group and editing keeps own name valid', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);

      await _open(tester, env);
      await tester.enterText(find.byType(TextField).first, 'Study');
      await tester.pump();
      await tester.tap(find.text('Add Study'));
      await tester.pumpAndSettle();

      final List<TaskGroup> groups = (await tester.runAsync(
        () => env.groups.groups(),
      ))!;
      expect(groups, hasLength(1));
      expect(groups.single.name, 'Study');
      expect(groups.single.color, kGroupColors.first.$2);

      // Edit it: own name is not "taken".
      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester, env, existing: groups.single);
      expect(find.text('Change group'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      final AuroraPillButton save = tester.widget<AuroraPillButton>(
        find.widgetWithText(AuroraPillButton, 'Save'),
      );
      expect(save.onPressed, isNotNull);

      await tester.enterText(find.byType(TextField).first, 'School');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final List<TaskGroup> after = (await tester.runAsync(
        () => env.groups.groups(),
      ))!;
      expect(after.single.name, 'School');
    });

    testWidgets('delete closes sheet and shows undo toast', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final TaskGroup g = (await env.groups.createGroup(
        name: 'Study',
        color: kGroupColors.first.$2,
      ));

      await _open(tester, env, existing: g);
      expect(find.text('Delete group'), findsOneWidget);
      await tester.tap(find.text('Delete group'));
      // Avoid pumpAndSettle: the 5s toast never settles.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Study deleted. Its tasks stay'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      final List<TaskGroup> afterDelete = (await tester.runAsync(
        () => env.groups.groups(),
      ))!;
      expect(afterDelete, isEmpty);

      await tester.tap(find.text('Undo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final List<TaskGroup> restored = (await tester.runAsync(
        () => env.groups.groups(),
      ))!;
      expect(restored, hasLength(1));
      expect(restored.single.name, 'Study');

      // Age past the toast timer.
      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
    });

    testWidgets('failed save keeps sheet open and shows toast', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);
      final _ThrowingGroupRepository bad = _ThrowingGroupRepository(
        env.db,
        env.ctx,
      );

      await _open(tester, env, groups: bad);
      await tester.enterText(find.byType(TextField).first, 'Study');
      await tester.pump();
      await tester.tap(find.text('Add Study'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Sheet still open with typed name.
      expect(find.text('New group'), findsOneWidget);
      final TextField field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'Study');
      expect(find.text('Could not save that group'), findsOneWidget);

      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders in light and dark at 200% without overflow', (
      WidgetTester tester,
    ) async {
      final Env env = Env();
      addTearDown(env.close);

      Future<void> pumpTheme({required bool dark, required Size size}) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(env.db),
              appClockProvider.overrideWithValue(env.ctx),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: dark ? AuroraThemeData.dark() : AuroraThemeData.light(),
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: const TextScaler.linear(2.0),
                ),
                child: Scaffold(
                  body: Builder(
                    builder: (BuildContext context) => Center(
                      child: TextButton(
                        onPressed: () => showGroupSheet(context),
                        child: const Text('open'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('New group'), findsOneWidget);
        expect(find.bySemanticsLabel('Group name'), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Close via the close button (last = the button, not barrier).
        await tester.tap(find.bySemanticsLabel('Close').last);
        await tester.pumpAndSettle();
      }

      await pumpTheme(dark: false, size: const Size(360, 800));
      await pumpTheme(dark: true, size: const Size(360, 800));
    });
  });
}
