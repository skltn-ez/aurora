/// The browser shell: menu on the left, the page in the middle and Talk on
/// the right, with the lost state and the narrow laptop layouts.
library;

import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/ui/food/food_page.dart';
import 'package:aurora/ui/habits/habits_page.dart';
import 'package:aurora/ui/habits/today_habits_section.dart';
import 'package:aurora/ui/insights/insights_page.dart';
import 'package:aurora/ui/money/money_page.dart';
import 'package:aurora/ui/money/wishlist_page.dart';
import 'package:aurora/ui/talk/talk_page.dart';
import 'package:aurora/ui/today/agenda_page.dart';
import 'package:aurora/ui/today/today_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/today/agenda_data.dart' show groupsProvider;
import '../ui/shared/shared.dart';
import 'browser_env.dart';
import 'browser_history.dart';
import 'settings_view.dart';
import 'side_menu.dart';
import 'web_actions.dart';
import 'web_buttons.dart';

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
    required this.link,
    required this.state,
    required this.env,
    required this.history,
  });

  final BrowserLink link;
  final BrowserLinkState state;
  final BrowserEnv env;
  final BrowserHistory history;

  @override
  ConsumerState<WebShell> createState() => _WebShellState();
}

class _WebShellState extends ConsumerState<WebShell> {
  static const double _menuFull = 216;
  static const double _menuCompact = 72;
  static const double _talkWidth = 348;
  static const double _talkBreak = 1180;
  static const double _menuBreak = 860;

  late String _page;
  String? _pane;
  late final Set<String> _opened;
  final FocusNode _talkFocus = FocusNode(debugLabel: 'web talk box');
  final ScrollController _settingsScroll = ScrollController();
  StreamSubscription<String>? _historySub;
  bool _talkOpen = false;
  bool _talkInline = true;

  @override
  void initState() {
    super.initState();
    final ({String page, String? pane}) start = parseWebHash(
      widget.history.initialHash,
    );
    _page = start.page;
    _pane = start.pane;
    _opened = <String>{start.page};
    _historySub = widget.history.changes.listen(_onHash);
    if (widget.history.initialHash == null) {
      widget.history.replace(webHashFor(start.page, start.pane));
    }
  }

  @override
  void didUpdateWidget(covariant WebShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.stage == BrowserLinkStage.lost &&
        widget.state.stage == BrowserLinkStage.connected) {
      unawaited(widget.env.session.refresh());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshStreams();
      });
    }
  }

  @override
  void dispose() {
    unawaited(_historySub?.cancel());
    _talkFocus.dispose();
    _settingsScroll.dispose();
    super.dispose();
  }

  bool get _linked => widget.state.stage == BrowserLinkStage.connected;

  void _refreshStreams() {
    ref.invalidate(settingsProvider);
    ref.invalidate(taskRepositoryProvider);
    ref.invalidate(habitRepositoryProvider);
    ref.invalidate(foodRepositoryProvider);
    ref.invalidate(moneyRepositoryProvider);
    ref.invalidate(wishRepositoryProvider);
    ref.invalidate(calendarRepositoryProvider);
    ref.invalidate(chatRepositoryProvider);
    ref.invalidate(suggestionRepositoryProvider);
    ref.invalidate(historyRepositoryProvider);
    ref.invalidate(memoryRepositoryProvider);
    ref.invalidate(groupsProvider);
  }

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
    if (!_talkInline) setState(() => _talkOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _talkFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final double width = mq.size.width;
    final bool compactMenu = width < _menuBreak;
    final bool talkInline = width >= _talkBreak;
    _talkInline = talkInline;
    final double menuWidth = compactMenu ? _menuCompact : _menuFull;
    final bool lost = !_linked;

    final Widget pages = _PageStack(
      page: _page,
      pane: _pane,
      env: widget.env,
      openPage: _go,
      openSettings: _goSettings,
      openTalk: _openTalk,
      settingsScroll: _settingsScroll,
    );

    final Widget pageArea = Opacity(
      opacity: lost ? 0.5 : 1,
      child: ExcludeFocus(
        excluding: lost,
        child: IgnorePointer(ignoring: lost, child: pages),
      ),
    );

    final Widget talk = TalkPanel(
      openPage: _go,
      openSettings: _goSettings,
      openTalk: _openTalk,
      focusNode: _talkFocus,
    );

    final Widget overlayTalk = AnimatedPositioned(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      top: 0,
      bottom: 0,
      right: _talkOpen ? 0 : -_talkWidth - 24,
      width: _talkWidth,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AuroraTheme.of(context).colors.ground,
          border: Border(
            left: BorderSide(color: AuroraTheme.of(context).colors.track),
          ),
          boxShadow: _talkOpen
              ? const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x22000000),
                    blurRadius: 24,
                    offset: Offset(-6, 0),
                  ),
                ]
              : const <BoxShadow>[],
        ),
        child: Opacity(
          opacity: lost ? 0.5 : 1,
          child: ExcludeFocus(
            excluding: lost,
            child: IgnorePointer(ignoring: lost, child: talk),
          ),
        ),
      ),
    );

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Material(
        color: AuroraTheme.of(context).colors.ground,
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
                      linked: _linked,
                      state: widget.state,
                      compact: compactMenu,
                      onSelect: (String id) => _go(id),
                      onRetry: () => unawaited(widget.link.retry()),
                      onDisconnect: () => unawaited(widget.link.disconnect()),
                    ),
                  ),
                  Expanded(
                    child: FocusTraversalOrder(
                      order: const NumericFocusOrder(2),
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: talkInline ? _talkWidth : 0,
                        ),
                        child: pageArea,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (talkInline)
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: _talkWidth,
                child: FocusTraversalOrder(
                  order: const NumericFocusOrder(3),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: AuroraTheme.of(context).colors.track,
                        ),
                      ),
                    ),
                    child: Opacity(
                      opacity: lost ? 0.5 : 1,
                      child: ExcludeFocus(
                        excluding: lost,
                        child: IgnorePointer(ignoring: lost, child: talk),
                      ),
                    ),
                  ),
                ),
              )
            else ...<Widget>[
              if (_talkOpen)
                Positioned(
                  left: menuWidth,
                  right: _talkWidth,
                  top: 0,
                  bottom: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _talkOpen = false),
                    child: const ColoredBox(color: Color(0x1A000000)),
                  ),
                ),
              overlayTalk,
              if (!_talkOpen)
                Positioned(
                  right: 20,
                  bottom: 20,
                  child: _TalkButton(
                    key: const ValueKey<String>('web-talk-button'),
                    enabled: _linked,
                    onTap: _openTalk,
                  ),
                ),
            ],
            if (lost)
              _LostBanner(
                left: menuWidth + 20,
                trying: widget.state.trying,
                lastSynced: widget.state.lastSynced,
                onRetry: () => unawaited(widget.link.retry()),
              ),
          ],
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
  });

  final String page;
  final String? pane;
  final BrowserEnv env;
  final ValueChanged<String> openPage;
  final ValueChanged<String?> openSettings;
  final VoidCallback openTalk;
  final ScrollController settingsScroll;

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
  });

  final ValueChanged<String> openPage;
  final ValueChanged<String?> openSettings;
  final VoidCallback openTalk;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final WebActions actions = WebActions(
      context: context,
      ref: ref,
      openPage: openPage,
      openSettings: (String pane) => openSettings(pane),
      openTalk: openTalk,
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
  const _TalkButton({super.key, required this.enabled, required this.onTap});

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
      message: 'Talk',
      child: Semantics(
        button: true,
        enabled: widget.enabled,
        label: 'Talk',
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
                  Icons.chat_bubble_outline,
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
    required this.lastSynced,
    required this.onRetry,
  });

  final double left;
  final bool trying;
  final DateTime? lastSynced;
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
