import 'package:aurora/agent/checkins/checkins.dart';
import 'package:aurora/agent/checkins/suggestion_rules.dart';
import 'package:aurora/agent/checkins/checkin_facts.dart';
import 'package:aurora/data/data.dart';

import '../../data/helpers.dart';

export '../../data/helpers.dart';

/// The fixed "now" for check-in tests: 22 Dec 2025, 09:00 UTC.
final DateTime kNow = DateTime.utc(2025, 12, 22, 9);

/// An in-memory environment whose clock starts at [now].
Env envAt([DateTime? now]) => Env(now: now ?? kNow);

/// Moves the fixed clock to [when] and runs check-ins there.
Future<CheckInRun> runAt(
  Env env,
  DateTime when, {
  Future<DateTime?> Function()? lastAppOpen,
}) async {
  env.clock.now = when;
  return checkInsFor(env, lastAppOpen: lastAppOpen).run(when);
}

CheckIns checkInsFor(Env env, {Future<DateTime?> Function()? lastAppOpen}) =>
    CheckIns(db: env.db, ctx: env.clock.ctx, lastAppOpen: lastAppOpen);

/// Every candidate the rules produce at [when], before limits and history.
Future<List<SuggestionCandidate>> candidatesAt(Env env, DateTime when) async {
  env.clock.now = when;
  final facts = await CheckInFacts.load(env.db, env.clock.ctx, when);
  return SuggestionRules.allCandidates(facts);
}

/// A UTC instant on [day] at [utcHour]:[minute], for entries and clock moves.
DateTime atDay(String day, int utcHour, [int minute = 0]) {
  final p = day.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2], utcHour, minute);
}

/// Every suggestion row, in any state.
Future<List<Suggestion>> allSuggestions(Env env) =>
    env.db.select(env.db.suggestions).get();

/// Open suggestion rows.
Future<List<Suggestion>> openSuggestions(Env env) =>
    env.suggestions.watchOpen().first;
