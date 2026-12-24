import 'package:aurora/online/online_ports.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/settings/online/fake_online_account.dart';
import 'support.dart';

Future<OnlineAccount?> _readAccount(WidgetTester tester, ShellEnv env) async {
  OnlineAccount? seen;
  await tester.pumpWidget(
    shellScope(
      env: env,
      child: Consumer(
        builder: (BuildContext context, WidgetRef ref, Widget? child) {
          seen = ref.watch(onlineAccountProvider);
          return const SizedBox();
        },
      ),
    ),
  );
  return seen;
}

void main() {
  testWidgets('the shell binds the online account when there is one', (
    WidgetTester tester,
  ) async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    final FakeOnlineAccount account = FakeOnlineAccount();
    addTearDown(account.close);
    final ShellEnv env = buildShellEnv(data, online: account);
    addTearDown(env.dispose);
    expect(await _readAccount(tester, env), same(account));
  });

  testWidgets('the online provider stays null without an account', (
    WidgetTester tester,
  ) async {
    final Env data = shellEnvData();
    addTearDown(data.close);
    final ShellEnv env = buildShellEnv(data);
    addTearDown(env.dispose);
    expect(await _readAccount(tester, env), isNull);
  });
}
