/// Patterns Aurora may offer to remember. Nothing is saved here: the caller
/// hands the text to MemoryRepository.propose, which asks the user first.
library;

import '../../data/data.dart';
import 'checkin_facts.dart';

/// A pattern worth proposing to memory.
class NoticedPattern {
  const NoticedPattern({
    required this.text,
    required this.topic,
    required this.sourceDetail,
  });

  final String text;

  /// One of [MemoryTopics].
  final String topic;
  final String sourceDetail;
}

/// The first pattern found, or null. Meal first, then habit timing.
NoticedPattern? noticedPattern(CheckInFacts f) => _sameMeal(f) ?? _sameTime(f);

/// The same meal (same items for the same meal type) on 4 of the last 7
/// days.
NoticedPattern? _sameMeal(CheckInFacts f) {
  final since = addDays(f.today, -7);
  final itemsByMeal = <String, List<String>>{};
  for (final i in f.mealItems) {
    itemsByMeal.putIfAbsent(i.mealId, () => []).add(i.name.trim());
  }
  final daysBySig = <String, Set<String>>{};
  final labelBySig = <String, String>{};
  for (final m in f.meals) {
    if (m.day.compareTo(since) < 0) continue;
    final names = itemsByMeal[m.id];
    if (names == null || names.isEmpty) continue;
    final sorted = [...names]..sort();
    final sig = '${m.mealType.toLowerCase()}|${sorted.join(',').toLowerCase()}';
    daysBySig.putIfAbsent(sig, () => {}).add(m.day);
    labelBySig[sig] = sorted.join(', ');
  }
  for (final sig in daysBySig.keys) {
    if (daysBySig[sig]!.length < 4) continue;
    final mealType = sig.substring(0, sig.indexOf('|'));
    final items = labelBySig[sig]!;
    final where = mealType.isEmpty ? '' : ' for ${mealType.toLowerCase()}';
    var text = 'Often has $items$where.';
    if (text.length > 140) text = '${text.substring(0, 137)}...';
    return NoticedPattern(
      text: text,
      topic: MemoryTopics.food,
      sourceDetail: 'Noticed from your last 7 days',
    );
  }
  return null;
}

/// A habit done around the same time in each of the last 3 weeks: each week
/// has a completion within 30 minutes of the median.
NoticedPattern? _sameTime(CheckInFacts f) {
  for (final h in f.habits) {
    final steps = f.habitSteps[h.id] ?? 0;
    final done = [
      for (final e in f.habitEntries)
        if (e.habitId == h.id &&
            HabitRepository.isDone(h, steps, e) &&
            e.day.compareTo(addDays(f.today, -21)) >= 0 &&
            e.day.compareTo(f.today) < 0)
          e,
    ];
    if (done.length < 3) continue;
    final minutes = [for (final e in done) f.minuteOf(DateTime.parse(e.atUtc))]
      ..sort();
    final median = minutes[minutes.length ~/ 2];
    var weeks = 0;
    for (var w = 0; w < 3; w++) {
      final newest = addDays(f.today, -7 * w - 1);
      final oldest = addDays(f.today, -7 * w - 7);
      final hit = done.any((e) {
        if (e.day.compareTo(oldest) < 0 || e.day.compareTo(newest) > 0) {
          return false;
        }
        return (f.minuteOf(DateTime.parse(e.atUtc)) - median).abs() <= 30;
      });
      if (hit) weeks++;
    }
    if (weeks < 3) continue;
    return NoticedPattern(
      text: '${h.name} usually happens around ${clockText(median)}.',
      topic: MemoryTopics.routine,
      sourceDetail: 'Noticed over the last 3 weeks',
    );
  }
  return null;
}
