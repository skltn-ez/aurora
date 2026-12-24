part of 'planner.dart';

/// Steps for starting and changing timers and answering questions about them.
extension _TimerSteps on Planner {
  Step _startTimer(StartTimer r, bool fromService) {
    if (r.length.inSeconds < 1) {
      return AskTimerLengthStep(name: r.name);
    }
    return ActStep(
      StartTimerAction(
        seconds: r.length.inSeconds,
        name: r.name,
        fromUtc: sentAt ?? ctx.now(),
      ),
      fromService: fromService,
    );
  }

  /// One change, or one for every timer going ("cancel all timers").
  Future<List<Step>> _changeTimers(ChangeTimer r, bool fromService) async {
    if (!r.all || r.name != null) return [await _changeTimer(r, fromService)];
    final DateTime now = ctx.now().toUtc();
    final List<Step> steps = [
      for (final t in await timers.all())
        if (t.isActiveAt(now) && _wouldChange(r.kind, t.phaseAt(now)))
          ActStep(
            ChangeTimerAction(
              timerId: t.id,
              kind: _timerKind(r.kind),
              name: timerTitle(t),
              seconds: r.kind == TimerChangeKind.addTime
                  ? r.amount.inSeconds
                  : 0,
            ),
            fromService: fromService,
          ),
    ];
    return steps.isEmpty ? const [SayStep('No timers are running.')] : steps;
  }

  bool _wouldChange(TimerChangeKind kind, TimerPhase phase) => switch (kind) {
    TimerChangeKind.pause => phase == TimerPhase.running,
    TimerChangeKind.resume => phase == TimerPhase.paused,
    _ => true,
  };

  Future<Step> _changeTimer(ChangeTimer r, bool fromService) async {
    final DateTime now = ctx.now().toUtc();
    final List<CountdownTimer> all = await timers.all();
    final List<CountdownTimer> active = [
      for (final t in all)
        if (t.isActiveAt(now)) t,
    ];
    final String? wanted = r.name?.trim();
    CountdownTimer? target;
    if (wanted != null && wanted.isNotEmpty) {
      final String low = wanted.toLowerCase();
      for (final t in active) {
        if (t.name.trim().toLowerCase() == low) {
          target = t;
          break;
        }
      }
      if (target == null && r.kind == TimerChangeKind.addTime) {
        for (final t in all) {
          if (!t.cancelled && t.name.trim().toLowerCase() == low) {
            target = t;
            break;
          }
        }
      }
      if (target == null) {
        if (active.isEmpty) return const SayStep('No timers are running.');
        return SayStep('There is no timer called "$wanted".');
      }
    } else {
      if (active.isEmpty) return const SayStep('No timers are running.');
      if (active.length > 1) {
        return AskTimerPickStep(
          kind: r.kind,
          seconds: r.amount.inSeconds,
          question: whichTimerQuestion(active),
          timers: [for (final t in active) TimerPick(t.id, timerTitle(t))],
        );
      }
      target = active.single;
    }
    return ActStep(
      ChangeTimerAction(
        timerId: target.id,
        kind: _timerKind(r.kind),
        name: timerTitle(target),
        seconds: r.kind == TimerChangeKind.addTime ? r.amount.inSeconds : 0,
      ),
      fromService: fromService,
    );
  }

  String _timerKind(TimerChangeKind kind) => switch (kind) {
    TimerChangeKind.cancel => 'cancel',
    TimerChangeKind.pause => 'pause',
    TimerChangeKind.resume => 'resume',
    TimerChangeKind.addTime => 'addTime',
  };

  Future<Step> _timerQuestion(TimerQuestion r) async {
    final List<CountdownTimer> all = await timers.all();
    return SayStep(timerQuestionAnswer(all, r.name, ctx.now().toUtc(), ctx));
  }
}
