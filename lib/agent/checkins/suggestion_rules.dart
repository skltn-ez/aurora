/// Picks which check-in suggestions to make now, and which open ones have
/// gone stale. Reads the database only; [CheckIns] writes the result.
library;

import 'dart:convert';

import '../../data/data.dart';
import 'checkin_action.dart';
import 'checkin_facts.dart';
import 'rules_money_food.dart';
import 'rules_schedule.dart';

/// At most this many suggestions are open at once.
const int checkInMaxOpen = 3;

/// A declined suggestion stays away for this many days.
const int checkInDeclineDays = 30;

/// The result of one planning pass.
class SuggestionPlan {
  const SuggestionPlan({
    required this.facts,
    required this.candidates,
    required this.stale,
    required this.notifiedToday,
  });

  final CheckInFacts facts;

  /// New suggestions to store, most useful first.
  final List<SuggestionCandidate> candidates;

  /// Open suggestions whose reason no longer holds, or whose group is off.
  final List<Suggestion> stale;

  /// True when a suggestion made today was already shown as a notification.
  final bool notifiedToday;
}

class SuggestionRules {
  SuggestionRules(this.db, this.ctx);

  final AuroraDatabase db;
  final AppClock ctx;

  /// Every candidate the rules see right now, before limits and history.
  static List<SuggestionCandidate> allCandidates(CheckInFacts f) => [
    ...slippingTaskRule(f),
    ...habitTimeRule(f),
    ...crowdedTomorrowRule(f),
    ...planMorningsRule(f),
    ...billReminderRule(f),
    ...categoryLimitRule(f),
    ...calorieGoalRule(f),
  ]..sort((a, b) => a.rank.compareTo(b.rank));

  /// Suggestions to make now. Nothing without enough data (each rule has its
  /// own minimum), nothing from a switched-off group, nothing declined in the
  /// last 30 days or accepted before, at most 3 open, one new per group a day.
  Future<List<SuggestionCandidate>> find(DateTime now) async =>
      (await plan(now)).candidates;

  /// Full planning pass: candidates, stale open suggestions and facts.
  Future<SuggestionPlan> plan(DateTime now) async {
    final f = await CheckInFacts.load(db, ctx, now);
    final raw = [
      for (final c in allCandidates(f))
        if (f.on(c.group)) c,
    ];
    final rawKeys = {for (final c in raw) c.key};

    final rows = await db.select(db.suggestions).get();
    final open = [
      for (final s in rows)
        if (s.state == 'open') s,
    ];
    final openKeys = {for (final s in open) _keyOf(s)};
    final accepted = {
      for (final s in rows)
        if (s.state == 'accepted') _keyOf(s),
    };
    final cutoff = now.toUtc().subtract(
      const Duration(days: checkInDeclineDays),
    );
    final declined = {
      for (final s in rows)
        if (s.state == 'dismissed' &&
            s.decidedAtUtc != null &&
            DateTime.parse(s.decidedAtUtc!).isAfter(cutoff))
          _keyOf(s),
    };
    final stale = [
      for (final s in open)
        if (!rawKeys.contains(_keyOf(s))) s,
    ];
    final validOpen = open.where((s) => rawKeys.contains(_keyOf(s))).length;

    final groupsToday = <String>{
      for (final s in rows)
        if (f.dayOf(DateTime.parse(s.createdAtUtc)) == f.today) _groupOf(s),
    };
    final notifiedToday = rows.any(
      (s) =>
          f.dayOf(DateTime.parse(s.createdAtUtc)) == f.today &&
          _payloadOf(s)['notified'] == true,
    );

    var room = checkInMaxOpen - validOpen;
    final chosen = <SuggestionCandidate>[];
    for (final c in raw) {
      if (room <= 0) break;
      if (openKeys.contains(c.key) ||
          accepted.contains(c.key) ||
          declined.contains(c.key)) {
        continue;
      }
      if (groupsToday.contains(c.group)) continue;
      chosen.add(c);
      groupsToday.add(c.group);
      room--;
    }
    return SuggestionPlan(
      facts: f,
      candidates: chosen,
      stale: stale,
      notifiedToday: notifiedToday,
    );
  }

  static Map<String, Object?> _payloadOf(Suggestion s) {
    if (s.payload == null) return const {};
    return (jsonDecode(s.payload!) as Map).cast<String, Object?>();
  }

  static String _keyOf(Suggestion s) => _payloadOf(s)['key'] as String? ?? '';

  static String _groupOf(Suggestion s) =>
      _payloadOf(s)['group'] as String? ?? '';
}
