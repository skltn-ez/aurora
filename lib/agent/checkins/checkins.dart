/// Check-ins: the on-phone rules that suggest changes, store them, and apply
/// one when the user says yes. No AI service and no network.
library;

import 'dart:convert';

import '../../data/data.dart';
import 'checkin_action.dart';
import 'checkin_apply.dart';
import 'checkin_facts.dart';
import 'checkin_patterns.dart';
import 'checkin_app_open.dart';
import 'suggestion_rules.dart';

export 'checkin_action.dart';
export 'checkin_facts.dart' show checkInWindowDays;
export 'suggestion_rules.dart' show checkInMaxOpen, checkInDeclineDays;

/// Whether [now] falls inside the user's quiet hours.
///
/// Quiet hours are off when the setting is off. A start equal to the end
/// means there is no quiet window. Otherwise the window may cross midnight,
/// and both ends are minutes of the day in the device zone.
Future<bool> inQuietHours(
  SettingsRepository settings,
  AuroraDatabase db,
  AppClock ctx,
  DateTime now,
) async {
  if (!await settings.getBool(SettingKeys.quietHours, fallback: true)) {
    return false;
  }
  final int from = await settings.getInt(
    SettingKeys.quietFromMinutes,
    fallback: 1320,
  );
  final int to = await settings.getInt(
    SettingKeys.quietToMinutes,
    fallback: 420,
  );
  if (from == to) return false;
  final String zone = await CheckInFacts.zoneFor(db, ctx);
  final int minute = minuteOfDayInZone(now.toUtc(), zone, ctx.zones);
  if (from < to) return minute >= from && minute < to;
  return minute >= from || minute < to;
}

/// A check-in run: what was stored and the one notification text, if any.
class CheckInRun {
  const CheckInRun({
    required this.created,
    required this.closed,
    this.notification,
    this.memoryProposed = false,
  });

  final List<Suggestion> created;

  /// Stale open suggestions closed by this run.
  final int closed;

  /// Lock-screen text for the most useful new suggestion, or null.
  final String? notification;

  /// True when a noticed pattern was offered to memory.
  final bool memoryProposed;
}

sealed class CheckInAccept {
  const CheckInAccept();
}

/// Applied. Pass [action] to `HistoryRepository.undoAction` to undo it.
final class CheckInAccepted extends CheckInAccept {
  const CheckInAccepted(this.action);
  final UndoableAction action;
}

/// The thing changed since the suggestion was made. Nothing was done.
final class CheckInUnchanged extends CheckInAccept {
  const CheckInUnchanged(this.reason);
  final String reason;
}

/// The suggestion was already answered.
final class CheckInNotOpen extends CheckInAccept {
  const CheckInNotOpen(this.state);
  final String state;
}

final class CheckInMissing extends CheckInAccept {
  const CheckInMissing();
}

class CheckIns {
  CheckIns({required this.db, required this.ctx, this.lastAppOpen});

  final AuroraDatabase db;
  final AppClock ctx;

  /// Overrides where the last foreground time comes from. Default: the
  /// setting that recordAppOpen writes (see checkin_app_open.dart).
  final Future<DateTime?> Function()? lastAppOpen;

  late final _suggestions = SuggestionRepository(db, ctx);
  late final _history = HistoryRepository(db, ctx);
  late final _rules = SuggestionRules(db, ctx);
  late final _memory = MemoryRepository(db, ctx);
  late final _settings = SettingsRepository(db, ctx);
  late final _applier = CheckInApplier(db, ctx);

  /// Runs queue one behind another, so two calls cannot interleave.
  Future<void> _tail = Future.value();

  Future<T> _serial<T>(Future<T> Function() body) {
    final run = _tail.then((_) => body());
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Plan, store and (maybe) notify. Safe to call often; the rules and the
  /// limits decide what is new.
  Future<CheckInRun> run(DateTime now) => _serial(() async {
    late CheckInRun result;
    await db.transaction(() async {
      final plan = await _rules.plan(now);
      var closed = 0;
      for (final s in plan.stale) {
        await _suggestions.expire(s.id);
        closed++;
      }

      // Quiet hours: nothing new is stored now; the next allowed run makes
      // it. So every suggestion can be notified once, when it is made.
      final fresh = await _inQuietHours(now)
          ? const <SuggestionCandidate>[]
          : plan.candidates;

      // At most one notification a day: the most useful new suggestion, and
      // only when the app has not been open in the last hour. The flag is
      // stored on that row, so a silent run leaves the day open.
      final pick = plan.notifiedToday ? null : _mostUseful(fresh);
      final notify = pick != null && !await _appOpenRecently(now) ? pick : null;

      final created = <Suggestion>[];
      for (final c in fresh) {
        created.add(
          await _suggestions.create(
            kind: c.kind,
            title: c.title,
            body: c.sentence,
            day: c.day,
            payload: {
              'key': c.key,
              'group': c.group,
              'rank': c.rank,
              'notified': identical(c, notify),
              'action': c.action.toJson(),
            },
          ),
        );
      }
      final String? text = notify?.lockText;

      var proposed = false;
      if (await _memory.noticingOn()) {
        final pattern = noticedPattern(plan.facts);
        if (pattern != null) {
          final r = await _memory.propose(
            text: pattern.text,
            topic: pattern.topic,
            sourceDetail: pattern.sourceDetail,
          );
          proposed = r is MemoryProposalReady;
        }
      }
      result = CheckInRun(
        created: created,
        closed: closed,
        notification: text,
        memoryProposed: proposed,
      );
    });
    return result;
  });

  /// The most useful candidate that may be notified (lowest rank).
  static SuggestionCandidate? _mostUseful(List<SuggestionCandidate> all) {
    SuggestionCandidate? best;
    for (final c in all) {
      if (!c.notifiable) continue;
      if (best == null || c.rank < best.rank) best = c;
    }
    return best;
  }

  /// True when the app was in the foreground within the last hour, so the
  /// user already has the suggestions on screen.
  Future<bool> _appOpenRecently(DateTime now) async {
    final opened = await (lastAppOpen?.call() ?? readLastAppOpen(db, now));
    if (opened == null || opened.isAfter(now.toUtc())) return false;
    return now.toUtc().difference(opened) < const Duration(hours: 1);
  }

  Future<bool> _inQuietHours(DateTime now) =>
      inQuietHours(_settings, db, ctx, now);

  /// Apply a suggestion's action. Does nothing and says why when the thing
  /// changed since, or when the suggestion was already answered.
  Future<CheckInAccept> accept(String id) => _serial(() async {
    final row = await (db.select(
      db.suggestions,
    )..where((s) => s.id.equals(id))).getSingleOrNull();
    if (row == null) return const CheckInMissing();
    if (row.state != 'open') return CheckInNotOpen(row.state);
    final payload = (jsonDecode(row.payload ?? '{}') as Map)
        .cast<String, Object?>();
    final action = CheckInAction.fromJson(
      (payload['action']! as Map).cast<String, Object?>(),
    );

    String? refused;
    try {
      final handle = await _history.runUndoable(() async {
        refused = await _applier.check(action);
        if (refused != null) throw _Refused();
        await _applier.apply(action);
        await _suggestions.decide(id, 'accepted');
      });
      return CheckInAccepted(handle);
    } on _Refused {
      return CheckInUnchanged(refused ?? 'It changed since.');
    }
  });
}

class _Refused implements Exception {}
