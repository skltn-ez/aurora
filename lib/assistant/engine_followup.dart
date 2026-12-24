part of 'engine.dart';

/// The answer when the user ends a pending reminder.
const String cancelledAnswer = 'Okay, nothing added.';

/// How long "remind me tonight" waits for its title.
const Duration pendingLife = Duration(minutes: 10);

const Set<String> _cancelWords = {
  'no',
  'cancel',
  'never mind',
  'nothing',
  'hoina',
};

/// The rules for a reminder that is waiting for its title, and for secrets.
extension _FollowUps on AssistantEngine {
  /// The waiting reminder, if it is still live. Always clears it.
  AskTitleStep? _takePending() {
    final step = _pendingTitle;
    final at = _pendingAt;
    _pendingTitle = null;
    _pendingAt = null;
    _pendingOwnerRowId = null;
    if (step == null || at == null) return null;
    return ctx.now().difference(at) <= pendingLife ? step : null;
  }

  /// The message waiting for its day, if it is still live. Always clears it.
  ({String rowId, String text, DateTime at})? _takePendingDay() {
    final waiting = _pendingDay;
    _pendingDay = null;
    if (waiting == null) return null;
    return ctx.now().difference(waiting.at) <= pendingLife ? waiting : null;
  }

  void _clearPending() {
    _pendingDay = null;
    _pendingTitle = null;
    _pendingAt = null;
    _pendingOwnerRowId = null;
    _pendingTimerName = null;
    _pendingTimerAt = null;
    _pendingTimerPick = null;
  }

  ({String name, DateTime at})? _takePendingTimer() {
    final String? name = _pendingTimerName;
    final DateTime? at = _pendingTimerAt;
    final bool pick = _pendingTimerPick != null;
    _pendingTimerName = null;
    if (!pick) _pendingTimerAt = null;
    if (name == null || at == null) return null;
    return ctx.now().difference(at) <= pendingLife
        ? (name: name, at: at)
        : null;
  }

  ({TimerChangeKind kind, int seconds, List<TimerPick> timers})?
  _takePendingTimerPick() {
    final ({TimerChangeKind kind, int seconds, List<TimerPick> timers})? pick =
        _pendingTimerPick;
    final DateTime? at = _pendingTimerAt;
    final bool length = _pendingTimerName != null;
    _pendingTimerPick = null;
    if (!length) _pendingTimerAt = null;
    if (pick == null || at == null) return null;
    return ctx.now().difference(at) <= pendingLife ? pick : null;
  }

  TimerPick? _matchTimerPick(String said, List<TimerPick> timers) {
    String clean(String value) => value
        .toLowerCase()
        .replaceAll(RegExp(r'\b(?:the|my|a|an|please|timer|one)\b'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    final String reply = clean(said);
    if (reply.isEmpty) return null;
    TimerPick? found;
    for (final TimerPick pick in timers) {
      final String name = clean(pick.name);
      if (name.isEmpty) continue;
      if (reply == name || reply.contains(name)) {
        if (found != null) return null;
        found = pick;
      }
    }
    return found;
  }

  String _timerKindWord(TimerChangeKind kind) => switch (kind) {
    TimerChangeKind.cancel => 'cancel',
    TimerChangeKind.pause => 'pause',
    TimerChangeKind.resume => 'resume',
    TimerChangeKind.addTime => 'addTime',
  };

  /// True for a refused secret, also when it is one part of several.
  bool _containsSecret(LocalAgentResult r) => switch (r) {
    RefusedSecret() => true,
    Several(:final results) => results.any(_containsSecret),
    _ => false,
  };

  bool _isCancel(String text) {
    final t = text
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[.!?]+$'), '')
        .trim();
    return _cancelWords.contains(t);
  }

  /// Plain words with no day or time of their own: the reminder's title.
  bool _isPlainTitle(LocalAgentResult r, String today) =>
      r is NotUnderstood ||
      (r is AddTask && r.time == null && dayKey(r.day) == today);

  String _titleFrom(LocalAgentResult r, String text) {
    final title = r is AddTask ? r.title : text.trim();
    return sentenceCase(title.length > 200 ? title.substring(0, 200) : title);
  }
}
