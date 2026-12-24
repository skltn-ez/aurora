/// The browser shell: menu on the left, the page beside it, and Talk in a
/// small window behind a button at the bottom right.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/habits/habits_page.dart';
import 'package:aurora/ui/habits/today_habits_section.dart';
import 'package:aurora/ui/insights/insights_page.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/money/wishlist_page.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/ui/today/agenda_page.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/shared/shared.dart';
import 'browser_env.dart';
import 'browser_history.dart';
import 'settings_view.dart';
import 'side_menu.dart';
import 'web_actions.dart';
import 'web_buttons.dart';
import 'web_connection.dart';
import 'web_storage.dart';

/// The page a hash points at, plus its Settings pane when it has one.
({String page, String? pane}) parseWebHash(String? hash) {
  final String raw = (hash ?? '').replaceFirst('#', '');
  final List<String> parts = raw
      .split('/')
      .where((String p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return (page: 'today', pane: null);
  final String page = webNavItems.any((WebNavItem n) => n.id == parts[0])
      ? parts[0]
      : 'today';
  final String? pane = page == 'settings' && parts.length > 1 ? parts[1] : null;
  return (page: page, pane: pane);
}

String webHashFor(String page, String? pane) =>
    page == 'settings' && pane != null ? '#/settings/$pane' : '#/$page';

class WebShell extends ConsumerStatefulWidget {
  const WebShell({
    super.key,
    required this.connection,
    required this.env,
    required this.history,
    this.simplePrefs,
  });

  final WebConnection connection;
  final BrowserEnv env;
  final BrowserHistory history;

  /// Remembers that the "Simple answers here" card was closed.
  final WebSimplePrefs? simplePrefs;

  @override
  ConsumerState<WebShell> createState() => _WebShellState();
}

class _WebShellState extends ConsumerState<WebShell> {
  static const double _menuFull = 216;
  static const double _menuCompact = 72;
  static const double _talkWidth = 384;
  static const double _talkHeight = 640;

  /// Lines get hard to follow on a wide screen, so the page stops here.
  static const double _pageWidth = 1120;
  static const double _menuBreak = 860;

  late String _page;
  String? _pane;
  late final Set<String> _opened;
  final FocusNode _talkFocus = FocusNode(debugLabel: 'web talk box');
  final ScrollController _settingsScroll = ScrollController();
  StreamSubscription<String>? _historySub;
  bool _talkOpen = false;
  late final WebSimplePrefs _simplePrefs;
  late bool _simpleHidden;

  @override
  void initState() {
    super.initState();
    final ({String page, String? pane}) start = parseWebHash(
      widget.history.initialHash,
    );
    _page = start.page;
    _pane = start.pane;
    _opened = <String>{start.page};
    _simplePrefs = widget.simplePrefs ?? createSimplePrefs();
    _simpleHidden = _simplePrefs.simpleHidden;
    _historySub = widget.history.changes.listen(_onHash);
    if (widget.history.initialHash == null) {
      widget.history.replace(webHashFor(start.page, start.pane));
    }
  }

  @override
  void dispose() {
    unawaited(_historySub?.cancel());
    _talkFocus.dispose();
    _settingsScroll.dispose();
    super.dispose();
  }

  bool get _linked => widget.connection.usable;

  void _onHash(String hash) {
    final ({String page, String? pane}) next = parseWebHash(hash);
    if (!mounted) return;
    setState(() {
      _page = next.page;
      _pane = next.pane;
      _opened.add(next.page);
    });
  }

  void _go(String page) {
    if (page == _page && (page != 'settings' || _pane == null)) return;
    setState(() {
      _page = page;
      if (page == 'settings') _pane = null;
      _opened.add(page);
    });
    widget.history.push(webHashFor(page, page == 'settings' ? null : _pane));
  }

  void _goSettings(String? pane) {
    if (_page == 'settings' && _pane == pane) return;
    setState(() {
      _page = 'settings';
      _pane = pane;
      _opened.add('settings');
    });
    widget.history.push(webHashFor('settings', pane));
  }

  void _openTalk() {
    if (!_linked) return;
    setState(() => _talkOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _talkFocus.requestFocus();
    });
  }

  void _closeTalk() {
    if (!_talkOpen) return;
    _talkFocus.unfocus();
    setState(() => _talkOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final double width = mq.size.width;
    final bool compactMenu = width < _menuBreak;
    final double menuWidth = compactMenu ? _menuCompact : _menuFull;
    final bool lost = widget.connection.lost;
    final bool online = widget.connection.online;

    final Widget pages = _PageStack(
      page: _page,
      pane: _pane,
      env: widget.env,
      openPage: _go,
      openSettings: _goSettings,
      openTalk: _openTalk,
      settingsScroll: _settingsScroll,
      hosted: online,
    );

    final Widget pageArea = Opacity(
      opacity: lost ? 0.5 : 1,
      child: ExcludeFocus(
        excluding: lost,
        child: IgnorePointer(ignoring: lost, child: pages),
      ),
    );

    final Widget talkPage = TalkPanel(
      openPage: _go,
      openSettings: _goSettings,
      openTalk: _openTalk,
      focusNode: _talkFocus,
      hosted: online,
    );
    final Widget talk = Column(
      children: <Widget>[
        if (online && !_simpleHidden)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.min(240.0, mq.size.height * 0.3),
            ),
            child: SingleChildScrollView(
              child: _SimpleAnswersCard(
                onClose: () {
                  _simplePrefs.hideSimple();
                  setState(() => _simpleHidden = true);
                },
              ),
            ),
          ),
        Expanded(child: talkPage),
      ],
    );

    final AuroraColors colors = AuroraTheme.of(context).colors;
    final Duration speed = mq.disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 180);
    // Kept built while hidden, so a half-typed message is still there.
    final Widget talkWindow = Positioned(
      right: 20,
      bottom: 88,
      width: math.min(_talkWidth, width - 40),
      height: math.max(200, math.min(_talkHeight, mq.size.height - 108)),
      child: ExcludeFocus(
        excluding: !_talkOpen || lost,
        child: ExcludeSemantics(
          excluding: !_talkOpen,
          child: IgnorePointer(
            ignoring: !_talkOpen || lost,
            child: AnimatedScale(
              key: const ValueKey<String>('web-talk-window'),
              duration: speed,
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomRight,
              scale: _talkOpen ? 1 : 0.9,
              child: AnimatedOpacity(
                duration: speed,
                opacity: !_talkOpen
                    ? 0
                    : lost
                    ? 0.5
                    : 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x40000000),
                        blurRadius: 32,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: colors.track),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      // Inside the fade: outside, it would freeze the
                      // window half closed.
                      child: TickerMode(enabled: _talkOpen, child: talk),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        if (_talkOpen)
          const SingleActivator(LogicalKeyboardKey.escape): _closeTalk,
      },
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: Material(
          color: colors.ground,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    FocusTraversalOrder(
                      order: const NumericFocusOrder(1),
                      child: SideMenu(
                        selected: _page,
                        opened: _opened,
                        connection: widget.connection,
                        compact: compactMenu,
                        onSelect: (String id) => _go(id),
                      ),
                    ),
                    Expanded(
                      child: FocusTraversalOrder(
                        order: const NumericFocusOrder(2),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: _pageWidth,
                            ),
                            child: pageArea,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              FocusTraversalOrder(
                order: const NumericFocusOrder(4),
                child: talkWindow,
              ),
              Positioned(
                right: 20,
                bottom: 20,
                child: FocusTraversalOrder(
                  order: const NumericFocusOrder(3),
                  child: _TalkButton(
                    key: const ValueKey<String>('web-talk-button'),
                    open: _talkOpen,
                    // It can always be closed, also without the phone.
                    enabled: _linked || _talkOpen,
                    onTap: _talkOpen ? _closeTalk : _openTalk,
                  ),
                ),
              ),
              if (lost)
                _LostBanner(
                  left: menuWidth + 20,
                  trying: widget.connection.trying,
                  onRetry: () => unawaited(widget.connection.retry()),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keeps every page built, so each keeps its place and its half-typed text.
class _PageStack extends StatelessWidget {
  const _PageStack({
    required this.page,
    required this.pane,
    required this.env,
    required this.openPage,
    required this.openSettings,
    required this.openTalk,
    required this.settingsScroll,
    required this.hosted,
  });

  final String page;
  final String? pane;
  final BrowserEnv env;
  final ValueChanged<String> openPage;
  final ValueChanged<String?> openSettings;
  final VoidCallback openTalk;
  final ScrollController settingsScroll;
  final bool hosted;

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = <Widget>[
      _page('today'),
      _page('agenda'),
      _page('habits'),
      _page('food'),
      _page('money'),
      _page('wish'),
      _page('insights'),
      _page('settings'),
    ];
    final int index = pages.length - 1;
    final int selected = switch (page) {
      'agenda' => 1,
      'habits' => 2,
      'food' => 3,
      'money' => 4,
      'wish' => 5,
      'insights' => 6,
      'settings' => index,
      _ => 0,
    };
    return IndexedStack(index: selected, children: pages);
  }

  Widget _page(String id) {
    return Consumer(
      builder: (BuildContext context, WidgetRef ref, Widget? _) {
        final WebActions actions = WebActions(
          context: context,
          ref: ref,
          openPage: openPage,
          openSettings: (String pane) => openSettings(pane),
          openTalk: openTalk,
          hosted: hosted,
        );
        return switch (id) {
          'today' => TodayPage(
            onOpenAgenda: () => openPage('agenda'),
            onOpenHabits: () => openPage('habits'),
            onOpenSettings: () => openSettings(null),
            onOpenCalendars: () => openSettings('cal'),
            onOpenFood: () => openPage('food'),
            onOpenMoney: () => openPage('money'),
            onOpenTalk: openTalk,
            onOpenCamera: () => unawaited(actions.addPhoto()),
            habitsSection: const TodayHabitsContent(),
            onAccept: (Suggestion suggestion) =>
                unawaited(actions.accept(suggestion)),
          ),
          'agenda' => AgendaPage(
            onOpenCalendars: () => openSettings('cal'),
            onSyncNow: () => unawaited(actions.syncCalendarsNow()),
          ),
          'habits' => const HabitsPage(),
          'food' => FoodPage(
            onOpenPhoto: () => unawaited(actions.addPhoto()),
            onOpenTalk: openTalk,
          ),
          'money' => MoneyPage(
            onScanReceipt: () => unawaited(actions.scanReceipt()),
            onOpenWishlist: () => openPage('wish'),
          ),
          'wish' => const WishlistPage(),
          'insights' => InsightsPage(
            onOpenAnalytics: () => openSettings('log'),
            onAccept: (Suggestion suggestion) =>
                unawaited(actions.accept(suggestion)),
          ),
          _ => WebSettingsView(
            pane: pane,
            onPane: (String? next) => openSettings(next),
            scrollController: settingsScroll,
          ),
        };
      },
    );
  }
}

class TalkPanel extends ConsumerWidget {
  const TalkPanel({
    super.key,
    required this.openPage,
    required this.openSettings,
    required this.openTalk,
    required this.focusNode,
    this.hosted = false,
  });

  final ValueChanged<String> openPage;
  final ValueChanged<String?> openSettings;
  final VoidCallback openTalk;
  final FocusNode focusNode;
  final bool hosted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final WebActions actions = WebActions(
      context: context,
      ref: ref,
      openPage: openPage,
      openSettings: (String pane) => openSettings(pane),
      openTalk: openTalk,
      hosted: hosted,
    );
    return TalkPage(
      onBack: () {},
      showBack: false,
      voice: false,
      panel: true,
      focusNode: focusNode,
      onOpenCamera: () => unawaited(actions.addPhoto()),
      onOpenKeys: () => openSettings('keys'),
      onOpenMemory: () => openSettings('mem'),
      onEdit: (CardEntry card) => unawaited(actions.editCard(card)),
    );
  }
}

class _TalkButton extends StatefulWidget {
  const _TalkButton({
    super.key,
    required this.open,
    required this.enabled,
    required this.onTap,
  });

  final bool open;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_TalkButton> createState() => _TalkButtonState();
}

class _TalkButtonState extends State<_TalkButton> {
  bool _hover = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Tooltip(
      message: widget.open ? 'Close Talk' : 'Talk',
      child: Semantics(
        button: true,
        enabled: widget.enabled,
        label: widget.open ? 'Close Talk' : 'Talk',
        onTap: widget.enabled ? widget.onTap : null,
        excludeSemantics: true,
        child: FocusableActionDetector(
          enabled: widget.enabled,
          onShowFocusHighlight: (bool value) =>
              setState(() => _focused = value),
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                if (widget.enabled) widget.onTap();
                return null;
              },
            ),
          },
          child: MouseRegion(
            cursor: widget.enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: GestureDetector(
              onTap: widget.enabled ? widget.onTap : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: widget.enabled ? c.accent : c.track,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _focused ? c.ink : const Color(0x00000000),
                    width: 2,
                  ),
                  boxShadow: _hover && widget.enabled
                      ? const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 16,
                            offset: Offset(0, 4),
                          ),
                        ]
                      : const <BoxShadow>[],
                ),
                child: Icon(
                  widget.open ? Icons.close : Icons.chat_bubble_outline,
                  size: 24,
                  color: widget.enabled ? c.white : c.mute3,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LostBanner extends StatelessWidget {
  const _LostBanner({
    required this.left,
    required this.trying,
    required this.onRetry,
  });

  final double left;
  final bool trying;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final bool large =
        MediaQuery.textScalerOf(context).scale(1) >= 1.4 ||
        MediaQuery.sizeOf(context).width < 760;
    final Widget text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          "I can't reach your phone",
          style: theme.text.body16.copyWith(
            color: c.ink,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          "You can still look around, but nothing can be changed until it's "
          "back. Check that the phone is on and on the same Wi-Fi.",
          style: theme.text.body15.copyWith(color: c.ink),
        ),
      ],
    );
    final Widget button = WebPillButton(
      label: trying ? 'Trying…' : 'Try again',
      onPressed: trying ? null : onRetry,
      minHeight: 48,
      fontSize: 16,
    );
    return Positioned(
      left: left,
      right: 20,
      top: 16,
      child: Semantics(
        liveRegion: true,
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.peach,
            borderRadius: BorderRadius.circular(28),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x2E000000),
                blurRadius: 30,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 14, 14),
            child: large
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      text,
                      const SizedBox(height: 12),
                      button,
                    ],
                  )
                : Row(
                    children: <Widget>[
                      Expanded(child: text),
                      const SizedBox(width: 16),
                      button,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The card Aurora online shows above Talk: the AI key stays on the phone,
/// but simple answers still work here.
class _SimpleAnswersCard extends StatelessWidget {
  const _SimpleAnswersCard({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.blue,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Simple answers here',
                      style: theme.text.body15Semi.copyWith(
                        color: c.ink,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Your AI key stays on your phone. I can still add things "
                      "and tell you what's next.",
                      style: theme.text.body15.copyWith(
                        color: c.ink,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Semantics(
                button: true,
                label: 'Close',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onClose,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(Icons.close, size: 16, color: c.ink),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
