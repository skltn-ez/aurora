/// Checks whether a command's whole object refers to an earlier message.
///
/// The local parser has no conversation context, so it must not guess what
/// "it", "that", "this", "them" or "those" refers to.
bool pointsAtEarlierMessage(String text) {
  final String command = text
      .trim()
      .replaceFirst(RegExp(r'[.!?]+$'), '')
      .trim();
  if (command.isEmpty) {
    return false;
  }

  const String pronoun = r'(?:it|that|this|them|those)';
  const String target =
      r'(?:income|spending|expense|task|reminder|food|meal|list|money)';
  const String qualifier =
      r'(?:\s+(?:as\s+(?:(?:a|an|the)\s+)?|'
      r'(?:to|in|into|for)\s+(?:(?:my|the)\s+)?|(?:a|an|the)\s+)'
      r'(?:income|spending|expense|task|reminder|food|meal|list|money))?';

  final RegExp addOrSave = RegExp(
    '^(?:(?:please|hey)\\s+)*(?:add|save|log|record|put)\\s+'
    '$pronoun$qualifier\$|^(?:(?:please|hey)\\s+)*make\\s+'
    '$pronoun\\s+(?:a|an|the)\\s+$target\$',
    caseSensitive: false,
  );
  if (addOrSave.hasMatch(command)) {
    return true;
  }

  final bool remindsAbout = RegExp(
    '^(?:(?:please|hey)\\s+)*remind\\s+me\\s+(?:about|of)\\s+'
    '$pronoun\$',
    caseSensitive: false,
  ).hasMatch(command);
  if (remindsAbout) {
    return true;
  }

  // "look at that" points back too: the app cannot know what to look at.
  return RegExp(
    '^(?:(?:please|hey)\\s+)*look\\s+at\\s+$pronoun\$',
    caseSensitive: false,
  ).hasMatch(command);
}
