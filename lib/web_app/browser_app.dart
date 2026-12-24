/// The browser app's root: connects to the phone, shows the code gate until
/// it is linked, then runs the laptop shell over the phone's database.
library;

import 'dart:async';

import 'package:aurora/app.dart';
import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/shared/shared.dart';
import 'browser_env.dart';
import 'browser_history.dart';
import 'gate_page.dart';
import 'session.dart';
import 'web_connection.dart';
import 'web_storage.dart';
import 'web_photo_picker.dart';
import 'web_scroll_behavior.dart';
import 'web_shell.dart';

class BrowserApp extends StatefulWidget {
  const BrowserApp({
    super.key,
    required this.link,
    required this.openSession,
    this.history,
    this.photoPicker,
  });

  /// The live link to the phone.
  final BrowserLink link;

  /// Builds the session for a connected link. Tests return a fake session.
  final BrowserSessionOpener openSession;

  /// The address bar. Null uses the browser's real history.
  final BrowserHistory? history;

  /// The file chooser for photos. Null uses the computer's file chooser.
  final BrowserPhotoPicker? photoPicker;

  @override
  State<BrowserApp> createState() => _BrowserAppState();
}

class _BrowserAppState extends State<BrowserApp> {
  late BrowserLinkState _state;
  late BrowserHistory _history;
  StreamSubscription<BrowserLinkState>? _sub;
  BrowserSession? _session;
  BrowserEnv? _env;

  /// The link dropped since [_session] was opened. Its database is dead, so
  /// the next connection needs a new session. The pages stay as they were.
  bool _stale = false;
  bool _opening = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _state = widget.link.state;
    _history = widget.history ?? createBrowserHistory();
    _sub = widget.link.watch().listen(_onLink, onError: (_) {});
    _syncSession();
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_sub?.cancel());
    final BrowserSession? session = _session;
    if (session != null) unawaited(session.close());
    super.dispose();
  }

  void _onLink(BrowserLinkState next) {
    if (!mounted) return;
    if (next.stage != BrowserLinkStage.connected) _stale = true;
    setState(() => _state = next);
    _syncSession();
  }

  Future<void> _syncSession() async {
    if (_state.stage == BrowserLinkStage.connected) {
      if ((_session != null && !_stale) || _opening) return;
      _opening = true;
      _stale = false;
      final BrowserSession? session;
      try {
        session = await widget.openSession(widget.link);
      } catch (_) {
        _opening = false;
        // The link may have dropped and come back while this one opened.
        if (mounted && _stale) unawaited(_syncSession());
        return;
      }
      if (!mounted || _closed) {
        if (session != null) unawaited(session.close());
        return;
      }
      _opening = false;
      if (session == null || _stale) {
        if (session != null) unawaited(session.close());
        if (_stale) unawaited(_syncSession());
        return;
      }
      final BrowserSession? old = _session;
      setState(() => _setSession(session));
      if (old != null) unawaited(old.close());
      return;
    }
    if (_state.stage != BrowserLinkStage.lost && _session != null) {
      final BrowserSession old = _session!;
      _setSession(null);
      unawaited(old.close());
    }
  }

  void _setSession(BrowserSession? session) {
    _session = session;
    _env = session == null
        ? null
        : BrowserEnv(
            session: session,
            link: widget.link,
            picker: widget.photoPicker,
          );
  }

  Brightness get _platformBrightness =>
      View.of(context).platformDispatcher.platformBrightness;

  @override
  Widget build(BuildContext context) {
    final BrowserSession? session = _session;
    final bool connected =
        session != null &&
        (_state.stage == BrowserLinkStage.connected ||
            _state.stage == BrowserLinkStage.lost);
    if (!connected) {
      final Brightness brightness = _platformBrightness;
      final ThemeData theme = brightness == Brightness.dark
          ? AuroraThemeData.dark()
          : AuroraThemeData.light();
      final BrowserLinkState shown = _state.stage == BrowserLinkStage.connected
          ? const BrowserLinkState(BrowserLinkStage.connecting)
          : _state;
      return MaterialApp(
        title: 'Aurora',
        debugShowCheckedModeBanner: false,
        scrollBehavior: const WebScrollBehavior(),
        theme: theme,
        home: GatePage(link: widget.link, state: shown),
      );
    }
    final BrowserEnv env = _env!;
    return env.scope(
      child: BrowserRoot(
        connection: WifiConnection(widget.link, _state),
        env: env,
        history: _history,
      ),
    );
  }
}

/// The app proper: the theme from Settings, the laptop layout and the shell.
/// Both the Wi-Fi browser and Aurora online open it.
class BrowserRoot extends ConsumerStatefulWidget {
  const BrowserRoot({
    super.key,
    required this.connection,
    required this.env,
    required this.history,
    this.simplePrefs,
  });

  final WebConnection connection;
  final BrowserEnv env;
  final BrowserHistory history;
  final WebSimplePrefs? simplePrefs;

  @override
  ConsumerState<BrowserRoot> createState() => _BrowserRootState();
}

class _BrowserRootState extends ConsumerState<BrowserRoot> {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  Map<String, Setting>? _lastSettings;

  @override
  Widget build(BuildContext context) {
    final Map<String, Setting>? all =
        ref.watch(settingsProvider).value ?? _lastSettings;
    if (all != null) _lastSettings = all;
    final ThemeMode mode = themeModeOf(all);
    final AuroraLook look = lookOf(all);

    return MaterialApp(
      title: 'Aurora',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const WebScrollBehavior(),
      navigatorKey: _navigator,
      themeMode: mode,
      theme: AuroraThemeData.light(look: look),
      darkTheme: AuroraThemeData.dark(look: look),
      builder: (BuildContext context, Widget? child) {
        return LaptopLayout(
          child: CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.escape): () {
                final NavigatorState? navigator = _navigator.currentState;
                if (navigator != null && navigator.canPop()) {
                  navigator.maybePop();
                }
              },
            },
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: kMaxTextScale,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
      home: WebShell(
        connection: widget.connection,
        env: widget.env,
        history: widget.history,
        simplePrefs: widget.simplePrefs,
      ),
    );
  }
}
