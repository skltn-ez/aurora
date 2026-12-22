/// Internal memory ("remember that ...") and secret-refusal parsing for the
/// local agent.
library;

import 'models.dart';

/// Rewrites first-person facts the way the memory page stores them:
/// "I'm vegetarian" becomes "You're vegetarian".
String normalizeFactText(String raw) {
  String text = raw.trim().replaceAll(RegExp(r'[.!]+$'), '').trim();
  text = text
      .replaceAll(RegExp(r"\bI'm\b", caseSensitive: false), "you're")
      .replaceAll(RegExp(r"\bI've\b", caseSensitive: false), "you've")
      .replaceAll(RegExp(r'\bI am\b', caseSensitive: false), "you're")
      .replaceAll(RegExp(r'\bI\b', caseSensitive: false), 'you')
      .replaceAll(RegExp(r'\bmy\b', caseSensitive: false), 'your')
      .replaceAll(RegExp(r'\bme\b', caseSensitive: false), 'you');
  text = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) {
    return text;
  }
  return text[0].toUpperCase() + text.substring(1);
}

FactTopic factTopicOf(String text) {
  final String low = text.toLowerCase();
  if (RegExp(
    r'\b(eat|food|vegetarian|vegan|allerg\w*|drink|coffee|tea|sugar|meat|'
    r'breakfast|lunch|dinner|hungry)\b',
  ).hasMatch(low)) {
    return FactTopic.food;
  }
  // Likes and dislikes count as food only when the object is food:
  // "I hate mushrooms" is food, "I hate loud noises" is routine.
  if (RegExp(
    r'\b(?:hate|hates|hated|dislike|dislikes|disliked|love|loves|loved|'
    r'prefer|prefers|preferred)\b.{0,30}\b(?:mushrooms?|nuts?|peanuts?|'
    r'eggs?|milk|dairy|cheese|yogurt|curd|meat|fish|shellfish|soy|gluten|'
    r'bread|rice|pasta|noodles?|onions?|garlic|corn|lentils?|beans?|'
    r'chocolate|sweets?|candy|fruits?|vegetables?|spicy|sweet|salty|'
    r'coffee|tea|alcohol|beer|wine)\b',
  ).hasMatch(low)) {
    return FactTopic.food;
  }
  if (RegExp(r'\b(paid|salary|rent|budget|money|spend|save|bills?)\b')
      .hasMatch(low)) {
    return FactTopic.money;
  }
  if (RegExp(r'\b(answers?|repl(y|ies)|talk|call (me|you)|emoji|tone|short)\b')
      .hasMatch(low)) {
    return FactTopic.talk;
  }
  return FactTopic.routine;
}

bool _luhnValid(String digits) {
  if (digits.length < 13 || digits.length > 19) {
    return false;
  }
  int sum = 0;
  bool doubleDigit = false;
  for (int i = digits.length - 1; i >= 0; i--) {
    int d = digits.codeUnitAt(i) - 48;
    if (doubleDigit) {
      d *= 2;
      if (d > 9) {
        d -= 9;
      }
    }
    sum += d;
    doubleDigit = !doubleDigit;
  }
  return sum % 10 == 0;
}

/// Returns the kind of secret in [text], or null when it holds none.
/// The returned value never contains the secret itself.
SecretKind? secretKindIn(String text) {
  final String low = text.toLowerCase();
  if (RegExp(r'password|passcode|pass phrase').hasMatch(low)) {
    return SecretKind.password;
  }
  if (RegExp(r'\botp\b|one[\s-]?time (?:password|code|pin)').hasMatch(low)) {
    return SecretKind.otp;
  }
  if (RegExp(r'\bpin\b').hasMatch(low)) {
    return SecretKind.pin;
  }
  if (RegExp(r'\bcvv\b|card number|credit card|debit card').hasMatch(low)) {
    return SecretKind.cardNumber;
  }
  if (RegExp(
    r'api[\s_-]?key|apikey|access token|auth token|secret key|'
    r'private key|bearer token',
  ).hasMatch(low)) {
    return SecretKind.apiKey;
  }
  // A bare card-shaped number is refused even without the words "card".
  for (final RegExpMatch match in RegExp(
    r'\d(?:[\d\s-]*\d)?',
  ).allMatches(text)) {
    final String digits = match.group(0)!.replaceAll(RegExp(r'\D'), '');
    if (_luhnValid(digits)) {
      return SecretKind.cardNumber;
    }
  }
  return null;
}

final RegExp _forgetPattern = RegExp(
  r'^(?:please\s+|hey\s+|ok(?:ay)?[,!\s]+|aurora[,!\s]+)*'
  r'forget\s+(?:that\s+|about\s+)?(.+?)\s*[.!]*$',
  caseSensitive: false,
);

final RegExp _rememberPattern = RegExp(
  r'^(?:please\s+|hey\s+|ok(?:ay)?[,!\s]+|aurora[,!\s]+)*'
  r'remember\s*[:,]?\s*(?:that\s+)?(.+?)\s*[.!]*$',
  caseSensitive: false,
);

LocalAgentResult? parseMemory(String text) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.endsWith('?')) {
    return null;
  }

  // "i am allergic to peanuts", "im vegetarian": the same fact the memory
  // page stores as "You're ...".
  final RegExpMatch? about = _aboutMePattern.firstMatch(trimmed);
  if (about != null) {
    final String fact = normalizeFactText('I am ${about.group(1)}');
    return RememberFact(text: fact, topic: factTopicOf(fact));
  }

  final RegExpMatch? forget = _forgetPattern.firstMatch(trimmed);
  if (forget != null) {
    final String fact = normalizeFactText(forget.group(1)!);
    if (fact.isEmpty) {
      return null;
    }
    return ForgetFact(text: fact);
  }

  final RegExpMatch? remember = _rememberPattern.firstMatch(trimmed);
  if (remember == null) {
    return null;
  }
  String payload = remember.group(1)!.trim();
  // "remember to buy milk" is a task, not a fact.
  if (RegExp(r'^to\b', caseSensitive: false).hasMatch(payload)) {
    return null;
  }
  payload = payload.replaceFirst(
    RegExp(r'^(?:this|it)\s*[:,\-–—]?\s*', caseSensitive: false),
    '',
  );
  if (payload.isEmpty) {
    return null;
  }

  final SecretKind? secret = secretKindIn(payload);
  if (secret != null) {
    return RefusedSecret(kind: secret);
  }

  final String fact = normalizeFactText(payload);
  if (fact.isEmpty) {
    return null;
  }
  return RememberFact(text: fact, topic: factTopicOf(fact));
}

/// "i am allergic to peanuts", "i'm vegetarian", "im vegan" (statements about
/// diet and allergies only).
final RegExp _aboutMePattern = RegExp(
  r"^(?:i\s+am|i'?m|im|i\s+am\s+a)\s+((?:allergic\s+to|lactose\s+intolerant|"
  r"vegetarian|vegan)\b.*?)\s*[.!]*$",
  caseSensitive: false,
);
