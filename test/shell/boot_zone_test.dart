import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets(
    'a time zone change builds a new environment and closes the old one',
    (WidgetTester tester) async {
      useTallPhone(tester);
      String zone = 'UTC';
      final List<ShellEnv> made = <ShellEnv>[];
      final List<Env> datas = <Env>[];
      for (int i = 0; i < 2; i++) {
        final Env data = shellEnvData();
        datas.add(data);
        await tester.runAsync(
          () => data.settings.setBool(ShellKeys.welcomeDone, true),
        );
        made.add(buildShellEnv(data, deviceZone: () async => zone));
      }
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        for (final ShellEnv env in made) {
          await tester.runAsync(() => env.dispose());
        }
      });
      // The first zone is recorded; only a later change rebuilds.
      await tester.runAsync(() => made[0].services.checkTimeZone());

      int opened = 0;
      await tester.pumpWidget(
        AuroraBoot(
          opener: () async => made[opened++],
          router: buildAuroraRouter(),
        ),
      );
      await flush(tester);
      expect(find.byType(TodayPage), findsOneWidget);

      zone = 'Asia/Karachi';
      await tester.runAsync(() => made[0].services.checkTimeZone());
      for (int i = 0; i < 40 && !made[0].isDisposed; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await settle(tester);
      }
      await flush(tester);

      expect(opened, 2, reason: 'one new environment for the new zone');
      expect(made[0].isDisposed, isTrue, reason: 'the old one is closed');
      expect(made[1].isDisposed, isFalse);
      expect(find.byType(TodayPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
