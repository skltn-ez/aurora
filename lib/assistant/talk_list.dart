/// A readable list answer kept in a chat row's payload. The app builds it
/// from its own data; the model's words never fill a row.
library;

import 'package:aurora/data/time.dart';

enum TalkListKind { tasks, events, day, habits, meals, spending, wish }

enum TalkListRowType { task, event, habit, meal, expense, wish }

const int maxTalkListRows = 30;

/// One row of a list answer.
final class TalkListRow {
  const TalkListRow({
    required this.type,
    required this.id,
    required this.title,
    this.minutes,
    this.right,
    this.done = false,
  });

  final TalkListRowType type;
  final String id;
  final String title;

  /// Minute of day, or null when the row has no time.
  final int? minutes;

  /// The short text on the right: "2:00 pm", "No time", "All day",
  /// "1,240 kcal", "Rs 450" or "3 of 8".
  final String? right;
  final bool done;

  Map<String, Object?> toJson() => {
    'type': type.name,
    'id': id,
    'title': title,
    'minutes': minutes,
    'right': right,
    'done': done,
  };
}

/// A heading plus up to 30 rows, stored beside a text answer.
final class TalkList {
  const TalkList({
    required this.heading,
    required this.kind,
    required this.day,
    required this.rows,
  });

  final String heading;
  final TalkListKind kind;

  /// The `yyyy-MM-dd` day the list was built for (the first day of a range).
  final String day;
  final List<TalkListRow> rows;

  Map<String, Object?> toJson() => {
    'heading': heading,
    'kind': kind.name,
    'day': day,
    'rows': [for (final TalkListRow row in rows) row.toJson()],
  };

  /// Null when the payload is missing or broken, so the row shows as text.
  static TalkList? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Map<String, Object?> m = Map<String, Object?>.from(raw);
    final Object? heading = m['heading'];
    final Object? day = m['day'];
    final Object? kindName = m['kind'];
    final Object? rawRows = m['rows'];
    if (heading is! String ||
        heading.trim().isEmpty ||
        day is! String ||
        !isValidDayKey(day) ||
        kindName is! String ||
        rawRows is! List ||
        rawRows.length > maxTalkListRows) {
      return null;
    }
    TalkListKind? kind;
    for (final TalkListKind value in TalkListKind.values) {
      if (value.name == kindName) {
        kind = value;
        break;
      }
    }
    if (kind == null) return null;
    final List<TalkListRow> rows = <TalkListRow>[];
    for (final Object? entry in rawRows) {
      if (entry is! Map) return null;
      final TalkListRow? row = _rowFromJson(Map<String, Object?>.from(entry));
      if (row == null) return null;
      rows.add(row);
    }
    return TalkList(
      heading: heading.trim(),
      kind: kind,
      day: day,
      rows: List<TalkListRow>.unmodifiable(rows),
    );
  }
}

TalkListRow? _rowFromJson(Map<String, Object?> m) {
  final Object? typeName = m['type'];
  final Object? id = m['id'];
  final Object? title = m['title'];
  final Object? minutes = m['minutes'];
  final Object? right = m['right'];
  final Object? done = m['done'];
  if (typeName is! String ||
      id is! String ||
      id.isEmpty ||
      title is! String ||
      title.trim().isEmpty) {
    return null;
  }
  if (minutes != null && (minutes is! int || minutes < 0 || minutes > 1439)) {
    return null;
  }
  if (right != null && right is! String) return null;
  if (done != null && done is! bool) return null;
  TalkListRowType? type;
  for (final TalkListRowType value in TalkListRowType.values) {
    if (value.name == typeName) {
      type = value;
      break;
    }
  }
  if (type == null) return null;
  return TalkListRow(
    type: type,
    id: id,
    title: title.trim(),
    minutes: minutes as int?,
    right: right as String?,
    done: done == true,
  );
}
