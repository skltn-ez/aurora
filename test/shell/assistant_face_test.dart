import 'package:aurora/data/data.dart';
import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/shell/shell_keys.dart';
import 'package:aurora/shell/shell_screen.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets('the assistant face setting drives the dock and Talk header', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => data.close());
    });
    await tester.runAsync(
      () => data.settings.setBool(ShellKeys.welcomeDone, true),
    );
    final ShellEnv env = buildShellEnv(data);
    await tester.pumpWidget(
      AuroraBoot(opener: () async => env, router: buildAuroraRouter()),
    );
    await settle(tester);
    expect(find.byType(ShellScreen), findsOneWidget);

    AuroraFace dockFace() => tester.widget<AuroraFace>(
      find.descendant(
        of: find.byType(AuroraDock),
        matching: find.byType(AuroraFace),
      ),
    );
    expect(dockFace().kind, AuroraFaceKind.smile);
    expect(dockFace().size, 56);
    expect(find.bySemanticsLabel('Ask Aurora'), findsOneWidget);

    await tester.runAsync(
      () => data.settings.setString(SettingKeys.assistantFace, 'pip'),
    );
    await flush(tester);
    expect(dockFace().kind, AuroraFaceKind.pip);

    await tester.tap(find.bySemanticsLabel('Ask Aurora'));
    await flush(tester);
    expect(find.byType(TalkPage), findsOneWidget);
    AuroraFace headerFace() => tester.widget<AuroraFace>(
      find.descendant(
        of: find.byType(TalkPage),
        matching: find.byType(AuroraFace),
      ),
    );
    expect(headerFace().kind, AuroraFaceKind.pip);
    expect(headerFace().size, 40);

    await tester.runAsync(
      () => data.settings.setString(SettingKeys.assistantFace, 'dot'),
    );
    await flush(tester);
    expect(headerFace().kind, AuroraFaceKind.dot);
    expect(tester.takeException(), isNull);
  });
}
