/// Aurora online in a browser: the gate until the copy is unlocked, then the
/// same laptop shell over the unlocked data.
library;

import 'dart:async';

import 'package:aurora/app.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/shared/shared.dart';
import '../online/browser/online_browser_extra.dart';
import '../online/browser/online_gate_extras.dart';
import 'browser_app.dart';
import 'browser_env.dart';
import 'browser_history.dart';
import 'online_connection.dart';
import 'online_gate.dart';
import 'session.dart';
import 'web_photo_picker.dart';
import 'web_scroll_behavior.dart';
import 'web_storage.dart';
import 'web_unload.dart';

/// Builds the session for an unlocked online copy. Null means none yet.
typedef OnlineSessionOpener = FutureOr<BrowserSession?> Function(
  OnlineBrowser browser,
);

class OnlineApp extends ConsumerWidget {
  const OnlineApp({
    super.key,
    required this.openSession,
    this.history,
    this.photoPicker,
    this.simplePrefs,
  });

  /// Builds the session once the gate is open. Tests return a fake session.
  final OnlineSessionOpener openSession;

  /// The address bar. Null uses the browser's real history.
  final BrowserHistory? history;

  /// The file chooser for photos. Null uses the computer's file chooser.
  final BrowserPhotoPicker? photoPicker;

  /// Remembers that the "Simple answers here" card was closed.
  final WebSimplePrefs? simplePrefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final OnlineBrowser? browser = ref.watch(onlineBrowserProvider);
    return _OnlineBody(
      browser: browser,
      openSession: openSession,
      history: history,
      photoPicker: photoPicker,
      simplePrefs: simplePrefs,
    );
  }
}

class _OnlineBody extends StatefulWidget {
  const _OnlineBody({
    required this.browser,
    required this.openSession,
    required this.history,
    required this.photoPicker,
    required this.simplePrefs,
  });

  final OnlineBrowser? browser;
  final OnlineSessionOpener openSession;
  final BrowserHistory? history;
  final BrowserPhotoPicker? photoPicker;
  final WebSimplePrefs? simplePrefs;

  @override
  State<_OnlineBody> createState() => _OnlineBodyState();
}

class _OnlineBodyState extends State<_OnlineBody> {
  late OnlineBrowserState _state;
  late BrowserHistory _history;
  StreamSubscription<OnlineBrowserState>? _sub;
  StreamSubscription<void>? _tabSub;
  BrowserSession? _session;
  BrowserEnv? _env;
  ProviderContainer? _container;
  bool _opening = false;
  bool _openFailed = false;

  @override
  void initState() {
    super.initState();
    _history = widget.history ?? createBrowserHistory();
    _state =
        widget.browser?.state ??
        const OnlineBrowserState(OnlineGate.signIn, noInternet: true);
    _listen();
    _syncSession();
  }

  @override
  void didUpdateWidget(covariant _OnlineBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.browser != widget.browser) {
      unawaited(_sub?.cancel());
      unawaited(_tabSub?.cancel());
      _sub = null;
      _tabSub = null;
      _state =
          widget.browser?.state ??
          const OnlineBrowserState(OnlineGate.signIn, noInternet: true);
      _listen();
      _syncSession();
    }
  }

  void _listen() {
    final OnlineBrowser? browser = widget.browser;
    if (browser == null) return;
    _sub = browser.watch().listen(_onState, onError: (_) {});
    final OnlineTabsBrowser? tabs = browser is OnlineTabsBrowser
        ? browser as OnlineTabsBrowser
        : null;
    if (tabs != null) {
      _tabSub = tabs.tabChanges.listen((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _onState(OnlineBrowserState next) {
    if (!mounted) return;
    setState(() => _state = next);
    _syncSession();
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_tabSub?.cancel());
    final BrowserSession? session = _session;
    if (session != null) unawaited(session.close());
    _container?.dispose();
    setUnloadWarning(false);
    super.dispose();
  }

  Future<void> _syncSession() async {
    final OnlineBrowser? browser = widget.browser;
    if (_state.gate != OnlineGate.open) {
      if (_session != null) {
        final BrowserSession old = _session!;
        final ProviderContainer? container = _container;
        _session = null;
        _env = null;
        _container = null;
        unawaited(old.close());
        _disposeLater(container);
        if (mounted) setState(() {});
      }
      return;
    }
    if (browser == null || _session != null || _opening) return;
    _opening = true;
    if (_openFailed) setState(() => _openFailed = false);
    BrowserSession? session;
    try {
      session = await widget.openSession(browser);
    } catch (_) {
      _opening = false;
      if (mounted) setState(() => _openFailed = true);
      return;
    }
    _opening = false;
    if (!mounted) {
      if (session != null) unawaited(session.close());
      return;
    }
    if (session == null) {
      if (mounted) setState(() {});
      return;
    }
    if (_state.gate != OnlineGate.open) {
      unawaited(session.close());
      return;
    }
    final BrowserSession ready = session;
    final BrowserEnv env = BrowserEnv(
      session: ready,
      link: null,
      picker: widget.photoPicker,
    );
    final ProviderContainer container = ProviderContainer(
      overrides: [
        onlineBrowserProvider.overrideWithValue(browser),
        ...env.overrides,
      ],
    );
    final ProviderContainer? old = _container;
    setState(() {
      _session = ready;
      _env = env;
      _container = container;
    });
    _disposeLater(old);
  }

  void _disposeLater(ProviderContainer? container) {
    if (container == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => container.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final OnlineBrowser? browser = widget.browser;
    final OnlineTabsBrowser? tabs = browser is OnlineTabsBrowser
        ? browser as OnlineTabsBrowser
        : null;
    if (tabs != null && tabs.heldByAnotherTab) {
      return _gatePage(context, OnlineAnotherTabPage(browser: tabs));
    }
    final bool open = browser != null && _state.gate == OnlineGate.open;
    setUnloadWarning(open && _state.sync.waiting > 0);

    if (!open) {
      if (browser == null) {
        return _gatePage(context, const OnlineServiceUnavailablePage());
      }
      if (_state.gate == OnlineGate.opening) {
        return _openingPage(context);
      }
      return _gatePage(
        context,
        OnlineGatePage(browser: browser, state: _state),
      );
    }

    final BrowserEnv? env = _env;
    final ProviderContainer? container = _container;
    if (env == null || container == null) return _openingPage(context);

    final OnlineConnection connection = OnlineConnection(
      browser: browser,
      state: _state,
      clock: env.clock,
    );
    return UncontrolledProviderScope(
      container: container,
      child: BrowserRoot(
        connection: connection,
        env: env,
        history: _history,
        simplePrefs: widget.simplePrefs,
      ),
    );
  }

  ThemeData _themeFor(BuildContext context) {
    final Brightness brightness = View.of(context)
        .platformDispatcher
        .platformBrightness;
    return brightness == Brightness.dark
        ? AuroraThemeData.dark()
        : AuroraThemeData.light();
  }

  Widget _frame(BuildContext context, Widget home) {
    return MaterialApp(
      title: 'Aurora',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const WebScrollBehavior(),
      theme: _themeFor(context),
      builder: (BuildContext context, Widget? child) =>
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: kMaxTextScale,
            child: child ?? const SizedBox.shrink(),
          ),
      home: home,
    );
  }

  Widget _gatePage(BuildContext context, Widget gate) => _frame(context, gate);

  Widget _openingPage(BuildContext context) {
    final ThemeData theme = _themeFor(context);
    final AuroraColors colors = theme.extension<AuroraTheme>()!.colors;
    return _frame(
      context,
      Scaffold(
        backgroundColor: colors.ground,
        body: Center(
          child: _openFailed
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      "I couldn't open your things. Reload this page to try "
                      'again.',
                      textAlign: TextAlign.center,
                      style: theme
                          .extension<AuroraTheme>()!
                          .text
                          .body16
                          .copyWith(color: colors.ink),
                    ),
                  ),
                )
              : AuroraFace(kind: AuroraFaceKind.smile, size: 56),
        ),
      ),
    );
  }
}
