/// Countdown timers ("20 min timer for microwave").
///
/// The running timers live in one setting that belongs to this phone: it is
/// never shown in History and never restored onto another phone. A timer
/// stores the instant it ends, not a counter, so it stays right while the app
/// is closed. Nothing is written when a timer simply runs out.
library;

import 'dart:convert';

import '../aurora_database.dart';
import '../ids.dart';
import '../settings_keys.dart';
import '../time.dart';
import '../watch.dart';
import 'settings_repository.dart';

/// The longest timer: a full day.
const Duration timerMax = Duration(hours: 24);

/// How many timers may count (or be paused) at once.
const int timerMaxActive = 10;

/// The longest timer name kept.
const int timerNameMaxLength = 60;

enum TimerPhase { running, paused, finished, cancelled }

class CountdownTimer {
  const CountdownTimer({
    required this.id,
    required this.name,
    required this.total,
    this.endsAtUtc,
    this.pausedLeft,
    this.cancelled = false,
  });

  final String id;

  /// What it is for ("Microwave"), or '' when nothing was said.
  final String name;

  /// The full length, with every added minute.
  final Duration total;

  /// When it ends, or ended. Null while paused.
  final DateTime? endsAtUtc;

  /// What is left while paused, else null.
  final Duration? pausedLeft;
  final bool cancelled;

  TimerPhase phaseAt(DateTime now) => cancelled
      ? TimerPhase.cancelled
      : pausedLeft != null
      ? TimerPhase.paused
      : endsAtUtc!.isAfter(now.toUtc())
      ? TimerPhase.running
      : TimerPhase.finished;

  /// Running or paused.
  bool isActiveAt(DateTime now) => switch (phaseAt(now)) {
    TimerPhase.running || TimerPhase.paused => true,
    TimerPhase.finished || TimerPhase.cancelled => false,
  };

  /// What is left at [now], never negative.
  Duration leftAt(DateTime now) {
    if (cancelled) return Duration.zero;
    final Duration left = pausedLeft ?? endsAtUtc!.difference(now.toUtc());
    return left.isNegative ? Duration.zero : left;
  }

  Map<String, Object?> _toJson() => {
    'id': id,
    'name': name,
    'total': total.inSeconds,
    'ends': endsAtUtc?.millisecondsSinceEpoch,
    'left': pausedLeft?.inMilliseconds,
    'off': cancelled,
  };

  static CountdownTimer? _fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? name = raw['name'];
    final Object? total = raw['total'];
    final Object? ends = raw['ends'];
    final Object? left = raw['left'];
    if (id is! String || name is! String || total is! int) return null;
    if (ends is! int && left is! int) return null;
    return CountdownTimer(
      id: id,
      name: name,
      total: Duration(seconds: total),
      endsAtUtc: ends is int
          ? DateTime.fromMillisecondsSinceEpoch(ends, isUtc: true)
          : null,
      pausedLeft: left is int ? Duration(milliseconds: left) : null,
      cancelled: raw['off'] == true,
    );
  }
}

/// Thrown by [TimerRepository.start] and [TimerRepository.addTime].
class TimerLimit implements Exception {
  const TimerLimit(this.message);

  /// A sentence for the user.
  final String message;
}

class TimerRepository {
  TimerRepository(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  late final SettingsRepository _settings = SettingsRepository(db, ctx);

  DateTime get _now => ctx.now().toUtc();

  /// Every timer still known, oldest first. Ended and cancelled ones stay for
  /// a day, so their cards can say what happened.
  Future<List<CountdownTimer>> all() async =>
      _decode(await _settings.getString(SettingKeys.countdownTimers));

  Stream<List<CountdownTimer>> watch() => watchTables(db, [db.settings], all);

  Future<CountdownTimer?> byId(String id) async {
    for (final CountdownTimer t in await all()) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Starts a timer. [from] is when it was asked for, when that is a little
  /// earlier than now, so thinking time never makes the timer late.
  Future<CountdownTimer> start({
    required Duration length,
    String name = '',
    DateTime? from,
    String who = 'user',
  }) => db.transaction(() async {
    if (length.inSeconds < 1 || length > timerMax) {
      throw const TimerLimit('A timer can be from 1 second to 24 hours.');
    }
    final DateTime now = _now;
    final List<CountdownTimer> list = await all();
    if (list.where((t) => t.isActiveAt(now)).length >= timerMaxActive) {
      throw const TimerLimit('$timerMaxActive timers are already going.');
    }
    final String clean = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    final CountdownTimer timer = CountdownTimer(
      id: newId(),
      name: clean.length > timerNameMaxLength
          ? clean.substring(0, timerNameMaxLength).trim()
          : clean,
      total: Duration(seconds: length.inSeconds),
      endsAtUtc: (from ?? now).toUtc().add(length),
    );
    final DateTime old = now.subtract(const Duration(days: 1));
    await _save([
      for (final t in list)
        if (t.isActiveAt(now) || (t.endsAtUtc?.isAfter(old) ?? false)) t,
      timer,
    ], who);
    return timer;
  });

  /// Pauses a running timer. Returns it, or null when it is not running.
  Future<CountdownTimer?> pause(String id, {String who = 'user'}) => _change(
    id,
    who,
    (t, now) => t.phaseAt(now) != TimerPhase.running
        ? null
        : CountdownTimer(
            id: t.id,
            name: t.name,
            total: t.total,
            pausedLeft: t.leftAt(now),
          ),
  );

  /// Lets a paused timer go on. Returns it, or null when it is not paused.
  Future<CountdownTimer?> resume(String id, {String who = 'user'}) => _change(
    id,
    who,
    (t, now) => t.phaseAt(now) != TimerPhase.paused
        ? null
        : CountdownTimer(
            id: t.id,
            name: t.name,
            total: t.total,
            endsAtUtc: now.add(t.pausedLeft!),
          ),
  );

  /// Adds time. A finished timer starts again with just [more]. Returns the
  /// timer, or null when it is gone or cancelled.
  Future<CountdownTimer?> addTime(
    String id,
    Duration more, {
    String who = 'user',
  }) => _change(id, who, (t, now) {
    final TimerPhase phase = t.phaseAt(now);
    if (phase == TimerPhase.cancelled || more.inSeconds < 1) return null;
    if (t.leftAt(now) + more > timerMax) {
      throw const TimerLimit('A timer can be 24 hours at most.');
    }
    return CountdownTimer(
      id: t.id,
      name: t.name,
      total: phase == TimerPhase.finished ? more : t.total + more,
      endsAtUtc: switch (phase) {
        TimerPhase.running => t.endsAtUtc!.add(more),
        TimerPhase.finished => now.add(more),
        TimerPhase.paused || TimerPhase.cancelled => null,
      },
      pausedLeft: phase == TimerPhase.paused ? t.pausedLeft! + more : null,
    );
  });

  /// Cancels a running or paused timer. Returns it, or null when there is
  /// nothing to cancel.
  Future<CountdownTimer?> cancel(String id, {String who = 'user'}) => _change(
    id,
    who,
    (t, now) => !t.isActiveAt(now)
        ? null
        : CountdownTimer(
            id: t.id,
            name: t.name,
            total: t.total,
            endsAtUtc: now,
            cancelled: true,
          ),
  );

  Future<CountdownTimer?> _change(
    String id,
    String who,
    CountdownTimer? Function(CountdownTimer t, DateTime now) edit,
  ) => db.transaction(() async {
    final List<CountdownTimer> list = await all();
    final int i = list.indexWhere((t) => t.id == id);
    if (i < 0) return null;
    final CountdownTimer? changed = edit(list[i], _now);
    if (changed == null) return null;
    list[i] = changed;
    await _save(list, who);
    return changed;
  });

  Future<void> _save(List<CountdownTimer> list, String who) =>
      _settings.setString(
        SettingKeys.countdownTimers,
        jsonEncode([for (final t in list) t._toJson()]),
        who: who,
      );

  /// A value that cannot be read counts as no timers, never as an error.
  static List<CountdownTimer> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final Object? list = jsonDecode(raw);
      if (list is! List) return [];
      return [for (final item in list) ?CountdownTimer._fromJson(item)];
    } on FormatException {
      return [];
    }
  }
}
