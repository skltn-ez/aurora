/// Internal small-talk parsing: greetings, thanks, sign-offs and "what can
/// you do". Nothing is stored for these.
library;

import 'models.dart';

/// Each pattern must match the whole sentence, so "hi, remind me ..." is a
/// task, not small talk.
final RegExp _greetingPattern = RegExp(
  r'^(?:(?:hello|hi|hey|hiya|yo|namaste|namaskar)'
  r'(?:\s+(?:there|aurora|sathi|dai|didi|bro|again))?|'
  r'good\s+(?:morning|afternoon|evening)|'
  r"how\s+are\s+you(?:\s+doing)?|how'?s\s+it\s+going|what'?s\s+up)"
  r'\s*[.!?]*$',
  caseSensitive: false,
);

final RegExp _thanksPattern = RegExp(
  r'^(?:(?:ok(?:ay)?\s+)?thanks?|thank\s+you|thx|thnx|ty|thanks?\s+a\s+lot|'
  r'thank\s+you\s+so\s+much|thanks?\s+(?:aurora|dai|didi|bro)|'
  r'dhanyabad|dhanyabaad|dhanyavad|dhanyebad)'
  r'\s*[.!?]*$',
  caseSensitive: false,
);

final RegExp _farewellPattern = RegExp(
  r"^(?:bye+|bye\s+bye|goodbye|good\s*night|see\s+you(?:\s+later)?|"
  r'take\s+care|later)'
  r'\s*[.!?]*$',
  caseSensitive: false,
);

final RegExp _capabilitiesPattern = RegExp(
  r'^(?:what\s+(?:can|could)\s+you\s+do|what\s+do\s+you\s+do|'
  r'what\s+are\s+you\s+for|what\s+can\s+you\s+help\s+(?:me\s+)?with|'
  r'help|who\s+are\s+you)'
  r'\s*[.!?]*$',
  caseSensitive: false,
);

/// Small talk, or null when [text] is a request.
SmallTalk? parseSmallTalk(String text) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  if (_capabilitiesPattern.hasMatch(trimmed)) {
    return const SmallTalk(kind: SmallTalkKind.capabilities);
  }
  if (_thanksPattern.hasMatch(trimmed)) {
    return const SmallTalk(kind: SmallTalkKind.thanks);
  }
  if (_farewellPattern.hasMatch(trimmed)) {
    return const SmallTalk(kind: SmallTalkKind.farewell);
  }
  if (_greetingPattern.hasMatch(trimmed)) {
    return const SmallTalk(kind: SmallTalkKind.greeting);
  }
  return null;
}
