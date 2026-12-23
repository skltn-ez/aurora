/// Finds the task or habit a message like "mark it done" points back to.
///
/// Only the recent conversation is read, newest first, and only names of
/// things that still exist count. Stored text is compared as data only.
library;

import 'package:aurora/assistant/matching.dart';
import 'package:aurora/assistant/request.dart' show privateNote;
import 'package:aurora/data/data.dart' hide MealItem;
import 'package:drift/drift.dart';

/// How far back a "done" with no name looks.
const Duration mentionedWithin = Duration(minutes: 30);

/// How many recent messages are read at most.
const int mentionedMessages = 6;

sealed class LastMentioned {
  const LastMentioned();
}

/// The newest message named exactly one open task.
final class LastMentionedTask extends LastMentioned {
  const LastMentionedTask(this.open);

  final OpenTask open;
}

/// The newest message named exactly one habit.
final class LastMentionedHabit extends LastMentioned {
  const LastMentionedHabit(this.habit);

  final Habit habit;
}

/// No recent message named anything that still exists.
final class LastMentionedNothing extends LastMentioned {
  const LastMentionedNothing();
}

/// The newest message that named anything named more than one thing.
final class LastMentionedMany extends LastMentioned {
  const LastMentionedMany(this.names);

  final List<String> names;
}

/// Reads the chat of the last [mentionedWithin] (at most [mentionedMessages]
/// messages, newest first, private notes skipped) and returns what its newest
/// naming message named.
Future<LastMentioned> findLastMentioned({
  required AuroraDatabase db,
  required AppClock ctx,
  required TaskRepository tasks,
}) async {
  final now = ctx.clock().toUtc();
  // Rows without text (cards) are skipped below, so read a few more.
  final rows =
      await (db.select(db.chatMessages)
            ..orderBy([(m) => OrderingTerm.desc(m.seq)])
            ..limit(40))
          .get();
  final messages = <String>[];
  for (final row in rows) {
    if (messages.length >= mentionedMessages) break;
    final at = DateTime.tryParse(row.atUtc)?.toUtc();
    if (at == null || at.isAfter(now)) continue;
    if (now.difference(at) > mentionedWithin) continue;
    final text = row.body?.trim() ?? '';
    if (text.isEmpty || text == privateNote) continue;
    messages.add(text);
  }
  if (messages.isEmpty) return const LastMentionedNothing();

  final open = await openTasks(db, tasks, ctx.today());
  final habits = await db.select(db.habits).get();
  for (final message in messages) {
    final found = <LastMentioned>[];
    for (final o in open) {
      if (_names(message, o.task.title)) {
        found.add(LastMentionedTask(o));
      }
    }
    for (final h in habits) {
      if (_names(message, h.name)) found.add(LastMentionedHabit(h));
    }
    if (found.isEmpty) continue;
    if (found.length == 1) return found.single;
    return LastMentionedMany([
      for (final f in found)
        switch (f) {
          LastMentionedTask(:final open) => open.task.title,
          LastMentionedHabit(:final habit) => habit.name,
          _ => '',
        },
    ]);
  }
  return const LastMentionedNothing();
}

final RegExp _wordChar = RegExp(r'[A-Za-z0-9]');

/// True when [text] holds the whole [name], in any letter case.
bool _names(String text, String name) {
  final wanted = name.trim().toLowerCase();
  if (wanted.isEmpty) return false;
  final lower = text.toLowerCase();
  var from = 0;
  while (true) {
    final at = lower.indexOf(wanted, from);
    if (at < 0) return false;
    final before = at == 0 ? '' : lower.substring(at - 1, at);
    final end = at + wanted.length;
    final after = end >= lower.length ? '' : lower.substring(end, end + 1);
    final beforeOk = before.isEmpty || !_wordChar.hasMatch(before);
    final afterOk = after.isEmpty || !_wordChar.hasMatch(after);
    if (beforeOk && afterOk) return true;
    from = at + 1;
  }
}
