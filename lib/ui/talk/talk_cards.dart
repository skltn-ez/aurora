/// The answer card on the Talk screen: a label, a title, a detail line and the
/// Edit, Undo, "Add it" and "Don't add" buttons that fit its state.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../assistant/assistant.dart';
import '../../assistant/cards.dart' show formatMinor;
import '../../assistant/timer_state.dart';
import '../../data/data.dart';
import '../../platform/reminders/reminders.dart' show NotificationAccess;
import '../money/money_providers.dart';
import '../settings/settings_services.dart';
import '../shared/shared.dart';
import 'talk_money.dart';

final _billsProvider = StreamProvider<List<Bill>>(
  (ref) => ref.watch(moneyRepositoryProvider).watchBills(),
);

/// Something Aurora added or wants to add.
class TalkCardView extends ConsumerWidget {
  const TalkCardView({
    super.key,
    required this.entry,
    required this.faded,
    this.onEdit,
    this.onUndo,
    this.onConfirm,
    this.onReject,
  });

  final CardEntry entry;
  final bool faded;
  final VoidCallback? onEdit;
  final VoidCallback? onUndo;
  final VoidCallback? onConfirm;
  final VoidCallback? onReject;

  static const double _width = 300;

  Bill? _billFor(WidgetRef ref) {
    final String? taskId = entry.targetId;
    if (taskId == null) return null;
    if (entry.kind != CardKind.task && entry.kind != CardKind.change) {
      return null;
    }
    final List<Bill>? bills = ref.watch(_billsProvider).value;
    if (bills == null) return null;
    for (final Bill bill in bills) {
      if (bill.taskId == taskId) return bill;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final CardState state = faded ? CardState.undone : entry.state;
    final bool live = state == CardState.added;
    final bool asking = state == CardState.asking;
    final bool gone = state == CardState.undone || state == CardState.declined;
    final String currency = ref.watch(currencyProvider);
    final Bill? bill = _billFor(ref);
    final String title = _billTitle(entry.title, bill);

    return Align(
      alignment: Alignment.centerLeft,
      child: AnimatedOpacity(
        opacity: gone ? 0.6 : 1,
        duration: AuroraMotion.maybe(context, AuroraMotion.fade),
        child: Container(
          width: _width,
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(6),
              topRight: Radius.circular(24),
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                entry.label,
                style: theme.text.body15.copyWith(color: c.mute),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: c.blue,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      title,
                      style: theme.text.title18.copyWith(color: c.ink),
                    ),
                  ),
                  if (bill != null)
                    TalkMoneyChip(
                      text: formatMinor(bill.amountMinor, currency),
                      style: theme.text.title18,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  if (entry.detail.isNotEmpty)
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: entry.kind == CardKind.meal
                                ? const Color(0x00000000)
                                : c.peach,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Semantics(
                            label: entry.detail,
                            excludeSemantics: true,
                            child: entry.kind == CardKind.meal
                                ? Text(
                                    entry.detail,
                                    style: theme.text.body15Medium.copyWith(
                                      color: c.mute2,
                                    ),
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : TalkMoneyText(
                                    text: entry.detail,
                                    style: theme.text.body15Medium.copyWith(
                                      color: c.ink,
                                    ),
                                    currency: currency,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                          ),
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  if (live && entry.canEdit && onEdit != null)
                    _CardLink(label: 'Edit', onTap: onEdit),
                  if (live && entry.canUndo && onUndo != null)
                    _CardLink(label: 'Undo', onTap: onUndo),
                ],
              ),
              if (asking) ...<Widget>[
                const SizedBox(height: 8),
                // A Wrap, so the two buttons drop onto two lines at large
                // text sizes instead of overflowing the card.
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    _CardButton(
                      label: 'Add it',
                      primary: true,
                      onTap: onConfirm,
                    ),
                    _CardButton(
                      label: "Don't add",
                      primary: false,
                      onTap: onReject,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A live countdown timer card. It reads the timer from the repository and
/// ticks once a second only while the timer runs and the card is visible.
class TalkTimerCard extends ConsumerStatefulWidget {
  const TalkTimerCard({
    super.key,
    required this.entry,
    this.faded = false,
    this.onUndo,
  });

  final CardEntry entry;
  final bool faded;
  final VoidCallback? onUndo;

  @override
  ConsumerState<TalkTimerCard> createState() => _TalkTimerCardState();
}

class _TalkTimerCardState extends ConsumerState<TalkTimerCard>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const double _width = 300;

  late final TimerRepository _timers;
  late final AnimationController _tick;
  StreamSubscription<List<CountdownTimer>>? _sub;
  List<CountdownTimer> _all = const <CountdownTimer>[];
  bool _loaded = false;
  NotificationAccess _notifications = NotificationAccess.unknown;

  DateTime get _now => _timers.ctx.now().toUtc();

  CountdownTimer? get _timer {
    final String? id = widget.entry.targetId;
    if (id == null) return null;
    for (final CountdownTimer t in _all) {
      if (t.id == id) return t;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _timers = TimerRepository(
      ref.read(databaseProvider),
      ref.read(appClockProvider),
    );
    _tick = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addStatusListener(_onTickStatus);
    WidgetsBinding.instance.addObserver(this);
    _sub = _timers.watch().listen(_onTimers, onError: (Object _) {});
    unawaited(_loadNotifications());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_sub?.cancel());
    _tick.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh());
      unawaited(_loadNotifications());
    }
  }

  Future<void> _loadNotifications() async {
    try {
      final NotificationAccess now = await ref
          .read(remindersPortProvider)
          .notificationAccess();
      if (mounted) setState(() => _notifications = now);
    } catch (_) {
      // Unknown: never claim notifications are off when they may be on.
    }
  }

  Future<void> _refresh() async {
    try {
      final List<CountdownTimer> fresh = await _timers.all();
      if (mounted) _onTimers(fresh);
    } catch (_) {
      // Keep showing what is already there.
    }
  }

  void _onTimers(List<CountdownTimer> timers) {
    if (!mounted) return;
    final CountdownTimer? before = _timer;
    final bool wasRunning =
        before != null && before.phaseAt(_now) == TimerPhase.running;
    setState(() {
      _all = timers;
      _loaded = true;
    });
    final CountdownTimer? after = _timer;
    final bool running =
        after != null && after.phaseAt(_now) == TimerPhase.running;
    if (running) {
      if (!_tick.isAnimating) _tick.forward(from: 0);
    } else if (_tick.isAnimating || wasRunning) {
      _tick.stop();
      _tick.value = 0;
    }
  }

  void _onTickStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    final CountdownTimer? t = _timer;
    final bool running = t != null && t.phaseAt(_now) == TimerPhase.running;
    setState(() {});
    if (running) _tick.forward(from: 0);
  }

  Future<void> _act(Future<Object?> Function() write) async {
    try {
      await write();
    } on TimerLimit catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text("Couldn't change the timer.")),
        );
      }
    }
  }

  String _speakLeft(Duration left) {
    final int minutes = (left.inSeconds / 60).ceil();
    if (minutes <= 1) return 'under a minute';
    return '$minutes minutes';
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final CardState state = widget.faded
        ? CardState.undone
        : widget.entry.state;
    final bool gone = state == CardState.undone || state == CardState.declined;
    final CountdownTimer? t = _timer;
    final String name = t == null
        ? (widget.entry.title.isEmpty ? 'Timer' : widget.entry.title)
        : timerTitle(t);
    final TimerPhase? phase = t?.phaseAt(_now);
    final bool off =
        _notifications == NotificationAccess.denied ||
        _notifications == NotificationAccess.permanentlyDenied;
    final bool active =
        phase == TimerPhase.running || phase == TimerPhase.paused;

    return Align(
      alignment: Alignment.centerLeft,
      child: AnimatedOpacity(
        opacity: gone ? 0.6 : 1,
        duration: AuroraMotion.maybe(context, AuroraMotion.fade),
        child: Container(
          width: _width,
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(6),
              topRight: Radius.circular(24),
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                widget.entry.label,
                style: theme.text.body15.copyWith(color: c.mute),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: c.blue,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.timer_outlined, size: 18, color: c.ink),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      name,
                      style: theme.text.title18.copyWith(color: c.ink),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (!gone) ..._body(context, theme, c, t, phase, off, active),
              if (!gone && widget.entry.canUndo && widget.onUndo != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: _CardLink(label: 'Undo', onTap: widget.onUndo),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    AuroraTheme theme,
    AuroraColors c,
    CountdownTimer? t,
    TimerPhase? phase,
    bool off,
    bool active,
  ) {
    if (t == null) {
      if (!_loaded) return const <Widget>[];
      return <Widget>[
        const SizedBox(height: 10),
        Text('Timer ended', style: theme.text.body16.copyWith(color: c.mute)),
      ];
    }
    final String label = timerTitle(t);
    if (phase == TimerPhase.cancelled) {
      return <Widget>[
        const SizedBox(height: 10),
        Text('Cancelled', style: theme.text.body16.copyWith(color: c.mute)),
      ];
    }
    if (phase == TimerPhase.finished) {
      final String at = t.endsAtUtc == null
          ? ''
          : timerClock(t.endsAtUtc!, _timers.ctx);
      return <Widget>[
        const SizedBox(height: 10),
        Text(
          'Finished at $at',
          style: theme.text.body16.copyWith(color: c.mute),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            _TimerButton(
              label: '+1 min',
              onTap: () => unawaited(
                _act(() => _timers.addTime(t.id, const Duration(minutes: 1))),
              ),
            ),
          ],
        ),
      ];
    }
    final Duration left = t.leftAt(_now);
    final double fraction = t.total.inMilliseconds <= 0
        ? 0
        : (left.inMilliseconds / t.total.inMilliseconds).clamp(0.0, 1.0);
    final bool running = phase == TimerPhase.running;
    final String status = running
        ? 'Ends at ${timerClock(t.endsAtUtc!, _timers.ctx)}'
        : 'Paused';
    return <Widget>[
      const SizedBox(height: 10),
      Semantics(
        container: true,
        label: '$label, ${_speakLeft(left)} left',
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            timerCountdown(left),
            style: theme.text.amount34.copyWith(
              color: c.ink,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      AuroraProgressBar(
        value: fraction,
        height: 4,
        color: c.accent,
        trackColor: c.track,
      ),
      const SizedBox(height: 8),
      Text(status, style: theme.text.body15.copyWith(color: c.mute)),
      if (off && active) ...<Widget>[
        const SizedBox(height: 6),
        Text(
          "Notifications are off, so this can't ring",
          style: theme.text.body14.copyWith(color: c.redink),
        ),
      ],
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          _TimerButton(
            label: running ? 'Pause' : 'Resume',
            primary: true,
            onTap: () => unawaited(
              _act(() => running ? _timers.pause(t.id) : _timers.resume(t.id)),
            ),
          ),
          _TimerButton(
            label: '+1 min',
            onTap: () => unawaited(
              _act(() => _timers.addTime(t.id, const Duration(minutes: 1))),
            ),
          ),
          _TimerButton(
            label: 'Cancel',
            onTap: () => unawaited(_act(() => _timers.cancel(t.id))),
          ),
        ],
      ),
    ];
  }
}

/// The card title without a trailing bracketed number that is the bill's own
/// amount. The stored title is never changed.
String _billTitle(String title, Bill? bill) {
  if (bill == null) return title;
  final RegExpMatch? match = RegExp(r'^(.*?)\s*\(\s*([^()]*?)\s*\)\s*$')
      .firstMatch(title);
  if (match == null) return title;
  final RegExpMatch? number = RegExp(r'([0-9][0-9,]*(?:\.[0-9]+)?)')
      .firstMatch(match.group(2)!);
  if (number == null) return title;
  final double? value = double.tryParse(number.group(1)!.replaceAll(',', ''));
  if (value == null || (value * 100).round() != bill.amountMinor) {
    return title;
  }
  final String head = match.group(1)!.trim();
  return head.isEmpty ? title : head;
}

class _TimerButton extends StatelessWidget {
  const _TimerButton({
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: primary ? c.pill : c.soft,
          borderRadius: BorderRadius.circular(22),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.text.button15.copyWith(
            color: primary ? c.onpill : c.ink,
          ),
        ),
      ),
    );
  }
}

class _CardLink extends StatelessWidget {
  const _CardLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 48),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9),
            child: Text(
              label,
              style: theme.text.link.copyWith(color: theme.link),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: primary ? c.pill : c.soft,
          borderRadius: BorderRadius.circular(22),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.text.button15.copyWith(
            color: primary ? c.onpill : c.ink,
          ),
        ),
      ),
    );
  }
}
