import 'package:aurora/router.dart';
import 'package:aurora/shell/boot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell/support.dart';

void main() {
  testWidgets('the app starts on the Welcome flow without errors', (
    WidgetTester tester,
  ) async {
    useTallPhone(tester);
    final Env data = shellEnvData();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => data.close());
    });

    await tester.pumpWidget(
      AuroraBoot(
        opener: () async => buildShellEnv(data),
        router: buildAuroraRouter(),
      ),
    );
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Get started'), findsOneWidget);
  });
}
