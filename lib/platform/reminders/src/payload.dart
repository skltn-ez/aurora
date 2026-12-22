/// The JSON payload carried by every Aurora reminder notification.
///
/// The scheduler writes it, the background action isolate reads it back, and
/// the diff engine uses it to recognise which pending OS alarms belong to the
/// current plan. `snz` marks one-shot snooze re-rings so the scheduler leaves
/// them alone.
library;

import 'dart:convert';

import 'planner.dart';

/// Action ids understood by the background handler and the notification
/// details builder.
abstract final class ReminderActions {
  static const done = 'aurora_done';
  static const snooze = 'aurora_snooze';
}

String _kindLetter(ReminderKind kind) => switch (kind) {
  ReminderKind.task => 't',
  ReminderKind.event => 'e',
  ReminderKind.habit => 'h',
};

String _encode({
  required String key,
  required ReminderKind kind,
  required String refId,
  required String day,
  required String title,
  required String body,
  required int atMillis,
  bool snoozed = false,
}) {
  return jsonEncode({
    'v': 1,
    'key': key,
    'k': _kindLetter(kind),
    'id': refId,
    'd': day,
    't': title,
    'b': body,
    'at': atMillis,
    if (snoozed) 'snz': true,
  });
}

/// Encode the payload for [p]. [snoozed] marks a re-ring created by the
/// Snooze action; those are never managed by the scheduler.
String reminderPayload(
  PlannedReminder p, {
  bool snoozed = false,
  int? ringAtMillis,
}) {
  return _encode(
    key: p.key,
    kind: p.kind,
    refId: p.refId,
    day: p.day,
    title: p.title,
    body: p.body,
    atMillis: ringAtMillis ?? p.ringAtUtc.millisecondsSinceEpoch,
    snoozed: snoozed,
  );
}

/// Encode a snooze re-ring of [p]: same reminder, new fire time, marked so
/// the scheduler ignores it.
String snoozeReminderPayload(ReminderPayload p, {required int ringAtMillis}) {
  return _encode(
    key: p.key,
    kind: p.kind,
    refId: p.refId,
    day: p.day,
    title: p.title,
    body: p.body,
    atMillis: ringAtMillis,
    snoozed: true,
  );
}

/// A decoded reminder payload.
class ReminderPayload {
  const ReminderPayload({
    required this.key,
    required this.kind,
    required this.refId,
    required this.day,
    required this.title,
    required this.body,
    required this.ringAtMillis,
    required this.snoozed,
  });

  final String key;
  final ReminderKind kind;
  final String refId;

  /// Occurrence day `yyyy-MM-dd` for the Done action.
  final String day;
  final String title;
  final String body;
  final int ringAtMillis;
  final bool snoozed;
}

/// Decode a payload produced by [reminderPayload] or
/// [snoozeReminderPayload]. Returns null for anything else (foreign
/// notifications, test notifications, garbage).
ReminderPayload? decodeReminderPayload(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return null;
    final j = decoded;
    final key = j['key'];
    final refId = j['id'];
    final day = j['d'];
    final at = j['at'];
    if (key is! String || refId is! String || day is! String) return null;
    final kind = switch (j['k']) {
      't' => ReminderKind.task,
      'e' => ReminderKind.event,
      'h' => ReminderKind.habit,
      _ => null,
    };
    if (kind == null || at is! int) return null;
    final t = j['t'];
    final b = j['b'];
    return ReminderPayload(
      key: key,
      kind: kind,
      refId: refId,
      day: day,
      title: t is String ? t : '',
      body: b is String ? b : '',
      ringAtMillis: at,
      snoozed: j['snz'] == true,
    );
  } on FormatException {
    return null;
  }
}
