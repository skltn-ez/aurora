part of 'engine.dart';

/// What the chat shows in place of a refused secret.
const String privateNote = 'Private text, not saved';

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

  void _clearPending() {
    _pendingTitle = null;
    _pendingAt = null;
    _pendingOwnerRowId = null;
  }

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
