/// The JSON payload carried by every Aurora timer notification.
///
/// It is recognised separately from a reminder payload, so the timer code
/// leaves reminder alarms alone and the reminder planner leaves timer alarms
/// alone.
library;

import 'dart:convert';

/// What a timer notification is for.
enum TimerNotice { run, done, late }

/// Action ids understood by the timer background handler.
abstract final class TimerActions {
  static const pause = 'aurora_timer_pause';
  static const resume = 'aurora_timer_resume';
  static const addMinute = 'aurora_timer_add_minute';
  static const cancel = 'aurora_timer_cancel';
  static const stop = 'aurora_timer_stop';
}

/// A decoded timer payload.
class TimerPayload {
  const TimerPayload({
    required this.timerId,
    required this.notice,
    required this.atMillis,
    required this.name,
    required this.signature,
    required this.exact,
  });

  /// The [CountdownTimer.id] this notification belongs to.
  final String timerId;
  final TimerNotice notice;

  /// The end time in ms since the epoch, or 0 for a paused timer.
  final int atMillis;

  /// The timer name at the time it was shown, for warning notifications.
  final String name;

  /// What the run notification was showing, so an unchanged one is not
  /// posted again.
  final String signature;

  /// Whether the scheduled alarm was set exact.
  final bool exact;
}

String _kindLetter(TimerNotice notice) => switch (notice) {
  TimerNotice.run => 'r',
  TimerNotice.done => 'd',
  TimerNotice.late => 'l',
};

/// Encode the payload for one timer notification.
String timerPayload({
  required String timerId,
  required TimerNotice notice,
  required int atMillis,
  required String name,
  required String signature,
  required bool exact,
}) {
  return jsonEncode({
    'v': 1,
    'tt': 'timer',
    'id': timerId,
    'k': _kindLetter(notice),
    'at': atMillis,
    'n': name,
    'sig': signature,
    'ex': exact,
  });
}

/// Decode a timer payload. Returns null for reminder payloads, test
/// notifications and anything else.
TimerPayload? decodeTimerPayload(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> || decoded['tt'] != 'timer') {
      return null;
    }
    final id = decoded['id'];
    final at = decoded['at'];
    if (id is! String || at is! int) return null;
    final notice = switch (decoded['k']) {
      'r' => TimerNotice.run,
      'd' => TimerNotice.done,
      'l' => TimerNotice.late,
      _ => null,
    };
    if (notice == null) return null;
    final name = decoded['n'];
    final signature = decoded['sig'];
    return TimerPayload(
      timerId: id,
      notice: notice,
      atMillis: at,
      name: name is String ? name : '',
      signature: signature is String ? signature : '',
      exact: decoded['ex'] == true,
    );
  } on FormatException {
    return null;
  }
}
