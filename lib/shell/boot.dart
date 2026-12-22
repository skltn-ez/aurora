/// The first widget. It paints a themed blank frame at once, opens the
/// database and the clock, then mounts the app with every port overridden.
/// If the database cannot be opened it shows a plain error screen with Try
/// again. The database file is never deleted.
library;

import 'dart:async';

import 'package:aurora/app.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/platform/reminders/reminders.dart';
import 'package:aurora/shell/shell_env.dart';
import 'package:aurora/ui/shared/shared.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Makes the [ShellEnv]. Tests pass a fake; the app uses [openShellEnv].
typedef EnvOpener = Future<ShellEnv> Function();

/// Opens the on-device database and the device clock, then wires the ports.
Future<ShellEnv> openShellEnv() async {
  final AuroraDatabase db = AuroraDatabase.open();
  try {
    // Force the file open now, so a failure shows here and not in a screen.
    await db.customSelect('SELECT 1').get();
  } catch (_) {
    await db.close();
    rethrow;
  }
  final AppClock clock = await _deviceClock();
  return ShellEnv.create(db: db, clock: clock);
}

Future<AppClock> _deviceClock() async {
  try {
    return await deviceAppClock();
  } catch (_) {
    return AppClock(clock: DateTime.now);
  }
}

/// Root of the app: a blank frame, then the app or the error screen.
class AuroraBoot extends StatefulWidget {
  const AuroraBoot({super.key, this.opener = openShellEnv, this.router});

  /// The router to use. Null means the app's own. Tests pass a fresh one.
  final GoRouter? router;

  /// Makes the environment. Replaced in tests.
  final EnvOpener opener;

  @override
  State<AuroraBoot> createState() => _AuroraBootState();
}

class _AuroraBootState extends State<AuroraBoot> {
  ShellEnv? _env;
  bool _failed = false;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    // The blank frame paints first; opening starts after it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    setState(() => _failed = false);
    try {
      final ShellEnv env = await widget.opener();
      if (!mounted) return;
      setState(() => _env = env);
      enableEdgeToEdge();
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShellEnv? env = _env;
    if (env != null) {
      return shellScope(
        env: env,
        child: AuroraApp(router: widget.router),
      );
    }
    final Brightness brightness = MediaQuery.platformBrightnessOf(context);
    final ThemeData theme = AuroraThemeData.of(brightness);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(
        body: SafeArea(
          child: _failed
              ? _ErrorScreen(onTryAgain: _open)
              : const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// A plain screen: nothing is deleted, so the user can simply try again.
class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen({required this.onTryAgain});

  final VoidCallback onTryAgain;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              "Aurora couldn't open its data.",
              style: text.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Nothing was deleted. Try again in a moment.',
              style: text.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: onTryAgain,
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps the system bars edge to edge; called once the app is up.
void enableEdgeToEdge() {
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
}
