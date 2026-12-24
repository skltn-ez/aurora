/// Words for timers shared by the planner, the AI request and the Talk card.
library;

import 'package:aurora/assistant/actions.dart';
import 'package:aurora/data/data.dart' hide MealItem;

/// "Microwave" or "Timer" when the timer has no name.
String timerTitle(CountdownTimer timer) {
  final String name = timer.name.trim();
  return name.isEmpty ? 'Timer' : sentenceCase(name);
}

/// The live countdown as the card shows it: "12:30" or "1:05:09".
String timerCountdown(Duration left) {
  final int total = left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
  final int hours = total ~/ 3600;
  final int minutes = (total % 3600) ~/ 60;
  final int seconds = total % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  if (hours > 0) return '$hours:${two(minutes)}:${two(seconds)}';
  return '$minutes:${two(seconds)}';
}

/// "12 min 30 s" or "1 h 5 min" for an answer.
String timerLeftWords(Duration left) {
  final int total = left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
  final int hours = total ~/ 3600;
  final int minutes = (total % 3600) ~/ 60;
  final int seconds = total % 60;
  final List<String> parts = <String>[];
  if (hours > 0) parts.add('$hours h');
  if (minutes > 0) parts.add('$minutes min');
  if (seconds > 0 || parts.isEmpty) parts.add('$seconds s');
  return parts.join(' ');
}

/// "10:42 am" in the phone's own time zone.
String timerClock(DateTime utc, AppClock ctx) =>
    clockText(minuteOfDayInZone(utc, ctx.zoneName, ctx.zones));

/// The one line the AI is given and the answer to "how long is left".
String timerAnswerLine(CountdownTimer timer, DateTime nowUtc, AppClock ctx) {
  final TimerPhase phase = timer.phaseAt(nowUtc);
  final String label = timer.name.trim().isEmpty
      ? 'Timer'
      : '${sentenceCase(timer.name.trim())} timer';
  final String left = timerLeftWords(timer.leftAt(nowUtc));
  final String? end = timer.endsAtUtc == null
      ? null
      : timerClock(timer.endsAtUtc!, ctx);
  return switch (phase) {
    TimerPhase.running => '$label: $left left, ends at $end.',
    TimerPhase.paused => '$label: paused, $left left.',
    TimerPhase.finished => '$label: finished at $end.',
    TimerPhase.cancelled => '$label: cancelled.',
  };
}

/// The running timers told to the AI, at most five.
String timerAiLine(CountdownTimer timer, DateTime nowUtc, AppClock ctx) {
  final String label = timer.name.trim().isEmpty
      ? 'Timer'
      : sentenceCase(timer.name.trim());
  final String left = timerLeftWords(timer.leftAt(nowUtc));
  final String end = timerClock(timer.endsAtUtc!, ctx);
  return '$label: $left left, ends at $end.';
}

/// "Which timer: Microwave or Rice?"
String whichTimerQuestion(List<CountdownTimer> active) {
  final List<String> names = [for (final t in active) timerTitle(t)];
  if (names.isEmpty) return 'No timers are running.';
  if (names.length == 1) return 'Timer: ${names.single}.';
  if (names.length == 2) return 'Which timer: ${names[0]} or ${names[1]}?';
  return 'Which timer: ${names.sublist(0, names.length - 1).join(', ')} '
      'or ${names.last}?';
}

/// The answer to "how long is left on the microwave" or "any timers running".
String timerQuestionAnswer(
  List<CountdownTimer> all,
  String? name,
  DateTime nowUtc,
  AppClock ctx,
) {
  final List<CountdownTimer> active = [
    for (final t in all)
      if (t.isActiveAt(nowUtc)) t,
  ];
  if (active.isEmpty) return 'No timers are running.';
  if (name != null && name.trim().isNotEmpty) {
    final String wanted = name.trim().toLowerCase();
    for (final t in active) {
      if (t.name.trim().toLowerCase() == wanted) {
        return timerAnswerLine(t, nowUtc, ctx);
      }
    }
    return 'No timers are running.';
  }
  return [for (final t in active) timerAnswerLine(t, nowUtc, ctx)].join('\n');
}
