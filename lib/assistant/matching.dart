/// Finds the task, habit or category the user named. Stored text is only
/// compared with the user's words; it is never read as an instruction.
library;

import 'package:aurora/assistant/sounds_like.dart';
import 'package:aurora/data/data.dart' hide MealItem;

/// A task and the day it is shown on (for a repeat: its next open day).
typedef OpenTask = ({Task task, String day});

sealed class TaskMatch {
  const TaskMatch();
}

final class FoundTask extends TaskMatch {
  const FoundTask(this.open);

  final OpenTask open;
}

/// Nothing matched. [names] are up to three open tasks to pick from.
final class NoTaskMatch extends TaskMatch {
  const NoTaskMatch(this.names);

  final List<String> names;
}

/// Several tasks matched. [names] are up to three of them.
final class ManyTaskMatch extends TaskMatch {
  const ManyTaskMatch(this.names);

  final List<String> names;
}

const _stopWords = {
  'the',
  'my',
  'a',
  'an',
  'to',
  'task',
  'remind',
  'me',
  'that',
  'it',
  'on',
  'at',
  'for',
  'of',
  'and',
  'please',
  'reminder',
  'this',
  'is',
  'with',
};

Set<String> _tokens(String text) => {
  for (final t in text.toLowerCase().split(RegExp(r'[^a-z0-9]+')))
    if (t.length >= 2 && !_stopWords.contains(t)) t,
};

/// Open tasks: one-offs not done (any day), and each repeating task's next
/// unfinished day within the week from [today]. Each task appears once.
Future<List<OpenTask>> openTasks(
  AuroraDatabase db,
  TaskRepository tasks,
  String today,
) async {
  final out = <OpenTask>[];
  final all = await db.select(db.tasks).get();
  for (final t in all) {
    if (repeatFromString(t.repeat) == RepeatRule.never && !t.done) {
      out.add((task: t, day: t.day));
    }
  }
  final occurrences = await tasks.occurrencesBetween(today, addDays(today, 7));
  final seen = <String>{};
  for (final o in occurrences) {
    if (o.repeats && !o.done && seen.add(o.task.id)) {
      out.add((task: o.task, day: o.day));
    }
  }
  out.sort((a, b) {
    final c = a.day.compareTo(b.day);
    return c != 0 ? c : a.task.title.compareTo(b.task.title);
  });
  return out;
}

/// Match the user's [words] against [open]. One full match is the task;
/// none or several is a question.
TaskMatch matchTask(String words, List<OpenTask> open) {
  final want = _tokens(words);
  final names = [for (final o in open.take(3)) o.task.title];
  if (want.isEmpty) return NoTaskMatch(names);
  final hits = <OpenTask>[];
  for (final o in open) {
    final have = _tokens(o.task.title);
    final full = want.every((w) => have.any((h) => h == w || h.startsWith(w)));
    if (full) hits.add(o);
  }
  if (hits.length == 1) return FoundTask(hits.single);
  if (hits.isEmpty) return NoTaskMatch(names);
  return ManyTaskMatch([for (final o in hits.take(3)) o.task.title]);
}

/// True when two names are the same words, ignoring case and spacing.
bool sameName(String a, String b) => _name(a) == _name(b);

String _name(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// The open task whose title is exactly [words], or null.
OpenTask? exactOpenTask(String words, List<OpenTask> open) {
  for (final o in open) {
    if (sameName(o.task.title, words)) return o;
  }
  return null;
}

sealed class WishMatch {
  const WishMatch();
}

final class FoundWish extends WishMatch {
  const FoundWish(this.wish);

  final Wish wish;
}

final class NoWishMatch extends WishMatch {
  const NoWishMatch();
}

final class ManyWishMatch extends WishMatch {
  const ManyWishMatch(this.wishes);

  final List<Wish> wishes;
}

/// Match the user's [words] against the unbought [wishes], the same way
/// tasks match. One full match is the wish; none or several is a question.
WishMatch matchWish(String words, List<Wish> wishes) {
  final want = _tokens(words);
  if (want.isEmpty) return const NoWishMatch();
  final hits = <Wish>[];
  for (final w in wishes) {
    final have = _tokens(w.name);
    final full = want.every(
      (word) => have.any((h) => h == word || h.startsWith(word)),
    );
    if (full) hits.add(w);
  }
  if (hits.length == 1) return FoundWish(hits.single);
  if (hits.isEmpty) return const NoWishMatch();
  return ManyWishMatch(hits);
}

/// The habit whose name is exactly [words], or null.
Future<Habit?> exactHabit(AuroraDatabase db, String words) async {
  final all = await db.select(db.habits).get();
  for (final h in all) {
    if (sameName(h.name, words)) return h;
  }
  return null;
}

/// The category whose name is the user's [name] (ignoring case), or one
/// that contains it, or null.
Category? closestCategory(List<Category> cats, String name) {
  final want = name.trim().toLowerCase();
  if (want.isEmpty) return null;
  for (final c in cats) {
    if (c.name.toLowerCase() == want) return c;
  }
  for (final c in cats) {
    final have = c.name.toLowerCase();
    if (want.length >= 3 && have.contains(want)) return c;
    if (have.length >= 3 && want.contains(have)) return c;
  }
  return null;
}

/// The category named "Other" of [kind], or null when there is none.
Category? fallbackCategory(List<Category> cats, String kind) {
  for (final c in cats) {
    if (c.kind == kind && c.name.toLowerCase() == 'other') return c;
  }
  return null;
}

/// Habits whose name matches [words]: the first full match, or null.
Future<Habit?> findHabit(AuroraDatabase db, String words) async {
  final want = _tokens(words);
  if (want.isEmpty) return null;
  final all = await db.select(db.habits).get();
  for (final h in all) {
    if (h.name.toLowerCase() == words.trim().toLowerCase()) return h;
  }
  for (final h in all) {
    final have = _tokens(h.name);
    if (want.every((w) => have.any((x) => x == w || x.startsWith(w)))) {
      return h;
    }
  }
  return null;
}

/// The one open task whose title, or a bill linked to it, sounds like
/// [words], or null.
Future<OpenTask?> soundTask(
  AuroraDatabase db,
  String words,
  List<OpenTask> open,
) async {
  final bills = await db.select(db.bills).get();
  final aliases = <String, List<String>>{
    for (final o in open) o.task.id: <String>[o.task.title],
  };
  for (final bill in bills) {
    if (bill.settled || bill.taskId == null) continue;
    final names = aliases[bill.taskId];
    if (names != null) names.add(bill.title);
  }
  final entries = <({String key, OpenTask task})>[];
  for (final o in open) {
    final names = aliases[o.task.id]!;
    entries.add((key: names.join(' '), task: o));
  }
  final title = soundAlike(words, [
    for (final o in open)
      SoundCandidate(
        title: aliases[o.task.id]!.join(' '),
        createdAtUtc: o.task.createdAtUtc,
        open: true,
      ),
  ]);
  if (title == null) return null;
  for (final entry in entries) {
    if (entry.key == title) return entry.task;
  }
  return null;
}

/// The one habit whose name sounds like [words], or null.
Future<Habit?> soundHabit(AuroraDatabase db, String words) async {
  final all = await db.select(db.habits).get();
  final title = soundAlike(words, [
    for (final h in all) SoundCandidate(title: h.name, open: true),
  ]);
  if (title == null) return null;
  for (final h in all) {
    if (h.name == title) return h;
  }
  return null;
}

/// Minute of day on the device clock, for "what's next".
int minuteNow(AppClock ctx) {
  final now = ctx.now();
  return now.hour * 60 + now.minute;
}
