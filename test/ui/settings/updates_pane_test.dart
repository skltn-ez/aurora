import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/updates/updates.dart';
import 'package:aurora/ui/settings/settings_services.dart';
import 'package:aurora/ui/settings/settings_values.dart';
import 'package:aurora/ui/settings/updates_pane.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final class _FakeUpdatesPort implements UpdatesPort {
  _FakeUpdatesPort(this.state);

  final UpdateState state;
  int retries = 0;
  int dismissals = 0;

  @override
  bool get isAvailable => true;

  @override
  Stream<UpdateState> watchState() => Stream<UpdateState>.value(state);

  @override
  String get currentVersion => '0.1.9';

  @override
  DateTime? get lastCheckedAt => null;

  @override
  Future<void> checkForUpdates() async {}

  @override
  Future<void> download() async {}

  @override
  void cancel() {}

  @override
  Future<void> install() async {}

  @override
  Future<void> openInstallSettings() async {}

  @override
  Future<void> retry() async => retries++;

  @override
  void dismiss() => dismissals++;
}

const String _latestRelease =
    'https://github.com/skltn-ez/aurora/releases/latest';

Widget _app({
  required _FakeUpdatesPort port,
  required List<Uri> opened,
  DateTime? now,
  bool dark = false,
  double textScale = 1,
}) {
  return ProviderScope(
    overrides: [
      updatesPortProvider.overrideWithValue(port),
      appClockProvider.overrideWithValue(
        AppClock(clock: () => now ?? DateTime(2026, 12, 22, 12)),
      ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AuroraThemeData.dark() : AuroraThemeData.light(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Consumer(
            builder: (BuildContext context, WidgetRef ref, Widget? _) =>
                UpdatesPane(
                  v: SettingsValues(ref, null),
                  openReleasePage: (Uri uri) async {
                    opened.add(uri);
                    return true;
                  },
                ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  _FakeUpdatesPort port,
  List<Uri> opened, {
  DateTime? now,
  bool dark = false,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      port: port,
      opened: opened,
      now: now,
      dark: dark,
      textScale: textScale,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final mode in <(String, bool, double)>[
    ('light', false, 1),
    ('dark', true, 1),
    ('large text', false, 2),
  ]) {
    final String label = mode.$1;
    final bool dark = mode.$2;
    final double scale = mode.$3;

    testWidgets('rate-limit card shows both buttons ($label)', (tester) async {
      final port = _FakeUpdatesPort(
        const UpdateFailed(
          reason: UpdateRateLimited(),
          currentVersion: '0.1.9',
        ),
      );
      final opened = <Uri>[];
      await _pump(tester, port, opened, dark: dark, textScale: scale);

      expect(find.text('GitHub is busy right now'), findsOneWidget);
      expect(
        find.text('Try again in about an hour. Version 0.1.9 keeps working.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Open the release page'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Open the release page'));
      await tester.tap(find.text('Open the release page'));
      await tester.pump();
      expect(opened, [Uri.parse(_latestRelease)]);

      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(port.retries, 1);
    });

    testWidgets(
      'unsafe download card offers no way around the check ($label)',
      (tester) async {
        final port = _FakeUpdatesPort(
          const UpdateUnsafe(
            reason: UnsafeReason.checksumMismatch,
            currentVersion: '0.1.9',
          ),
        );
        final opened = <Uri>[];
        await _pump(tester, port, opened, dark: dark, textScale: scale);

        expect(find.text('Download again'), findsOneWidget);
        expect(find.text('Open the release page'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('rate-limit card shows the retry time when known', (
    tester,
  ) async {
    final port = _FakeUpdatesPort(
      UpdateFailed(
        reason: UpdateRateLimited(retryAt: DateTime(2026, 12, 22, 11, 40)),
        currentVersion: '0.1.9',
      ),
    );
    await _pump(tester, port, <Uri>[], now: DateTime(2026, 12, 22, 11));

    expect(
      find.text('Try again after 11:40 am. Version 0.1.9 keeps working.'),
      findsOneWidget,
    );
  });
}
