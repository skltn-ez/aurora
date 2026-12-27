/// Internal question parsing ("what's next?", "how much is left?") for the
/// local agent.
library;

import 'models.dart';

String _questionText(String text) {
  return text
      .trim()
      .replaceAll('\u2019', "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[?!.]+$'), '')
      .toLowerCase();
}

bool _questionish(String text, String low) {
  if (text.trim().endsWith('?')) {
    return true;
  }
  return RegExp(
    r'^(?:please\s+|hey\s+|ok(?:ay)?[,!\s]+|aurora[,!\s]+|so\s+|um\s+)*'
    r'(?:what|whats|how|when|where|which|who|whom|whose|why|can|could|do|does|'
    r'did|is|are|any|anything|something|everything|nothing|'
    r'show|tell|list|see|suggest)\b',
  ).hasMatch(low);
}

LocalAgentResult? parseQuestion(String text) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final String low = _questionText(trimmed);
  if (low.isEmpty) {
    return null;
  }

  // Memory listing is a question even without a question mark.
  if (RegExp(
    r'\bwhat do you (know|remember)\b|\bwhat did i tell you\b|'
    r'\b(?:show|list|see)\b.{0,30}\b(memories|memory|facts?|notes?)\b|'
    r'\bwhat are\b.{0,20}\b(memories|facts?)\b',
  ).hasMatch(low)) {
    return const ListFacts();
  }

  // "How was yesterday", "show yesterday's logs" and the like are about a
  // whole past day, not a list of one type of thing.
  if (RegExp(
    r"^(?:how was yesterday|"
    r'how did i do yesterday|'
    r'what did i do yesterday|'
    r'what did i log yesterday|'
    r"(?:(?:show|see|list|view|can you see|u can'?t see|you can'?t see) )?"
    r"(?:me )?yesterday'?s? logs?)$",
  ).hasMatch(low)) {
    return const Question(kind: QuestionKind.yesterday);
  }

  // Consistency questions come before the week summary, which also reads
  // "this week".
  if (RegExp(
    r'\bhow consistent\b|\bam i consistent\b|\bmy consistency\b|'
    r'\bhow are my habits going\b|\bmy streaks?\b',
  ).hasMatch(low)) {
    return const Question(kind: QuestionKind.consistency);
  }

  // A week summary is distinctive enough to not need a question mark,
  // unless the question is really about spending ("how much did I spend
  // this week" is a budget question).
  if (!RegExp(r'\b(spend|spent|spending|money|budget|cost|paid|pay|bought)\b')
          .hasMatch(low) &&
      RegExp(
        r'\b(this week|week so far|weekly (summary|recap|review)|'
        r'how was my week|past week|last (7|seven) days|'
        r'how did (my|the) week go)\b',
      ).hasMatch(low)) {
    return const Question(kind: QuestionKind.weekSummary);
  }

  // "What bills are due?", "show my bills".
  if (RegExp(
    r'^(?:(?:what|which)\s+bills?\b.{0,30}|(?:show|list|see)\s+(?:me\s+)?'
    r'(?:my\s+|the\s+)?bills?|(?:my|the)\s+bills?|'
    r'(?:do\s+i\s+have|are\s+there)\s+(?:any\s+)?bills?\b.{0,30})[?.!]*$',
  ).hasMatch(low)) {
    return const Question(kind: QuestionKind.billsDue);
  }

  if (!_questionish(trimmed, low)) {
    return null;
  }

  if (RegExp(
    r'\b(budget|afford|how much (money|did i spend|have i spent|is left)|'
    r'money left|spending left|left this month|over budget|under budget|'
    r'how much did i (spend|pay)|remaining (money|budget)|'
    r'did i spend|have i spent|spent (today|yesterday|this week)|'
    r'spending (today|this week|yesterday)|'
    r'how much (can|could|should|may) i (still )?(spend|afford)|'
    r'can i (still )?(spend|afford))\b',
  ).hasMatch(low)) {
    return const Question(kind: QuestionKind.budgetLeft);
  }

  final bool foodAdvice =
      !RegExp(r'\b(how much|how many)\b').hasMatch(low) &&
      RegExp(
        r'\b(should i|can i|what to eat|what to have|what can i|'
        r'what should i|suggest|ideas)\b',
      ).hasMatch(low);

  if (RegExp(
        r'\b(calories?|kcal|food|protein|carbs?|fat|eat|eating|ate|eaten|drank|'
        r'meal|dinner|lunch|breakfast|snack|cook)\b',
      ).hasMatch(low) &&
      RegExp(
        r'\b(left|remaining|have i eaten|eaten|how much|how many|'
        r'food today|still to eat|should i|what should i|can i|'
        r'what to eat|what to have|what can i|suggest|ideas)\b',
      ).hasMatch(low)) {
    return Question(kind: QuestionKind.foodLeft, advice: foodAdvice);
  }

  if (!RegExp(
        r'\b(calories?|kcal|food|protein|carbs?|fat|eat|eating|ate|eaten|drank|'
        r'meal|dinner|lunch|breakfast|snack|budget|afford|money|spend|spent|'
        r'spending|cost|paid|pay|bought|buy|income|salary|rent|bill|bills|'
        r'cash|price|prices|and|then)\b',
      ).hasMatch(low) &&
      RegExp(
        r"\bwhat'?s (?:for|on|happening) tomorrow\b|"
        r"\bwhat is (?:for|on|happening) tomorrow\b|"
        r"\bwhat'?s tomorrow\b(?!')|\bwhat is tomorrow\b(?!')|"
        r'\bwhat do i have tomorrow\b|'
        r'\bdo i have anything tomorrow\b|\banything tomorrow\b|'
        r"\bshow me tomorrow\b|\btomorrow'?s plan\b",
      ).hasMatch(low)) {
    return const Question(kind: QuestionKind.tomorrow);
  }

  if (RegExp(
    r"\bwhat'?s next\b|\bwhat is next\b|\bwhats next\b|"
    r"\bwhat'?s coming up\b|\bwhat do i have next\b|\bnext up\b|"
    r"\bmy schedule\b|\bwhat'?s on (the )?(calendar|schedule)\b|"
    r"\bwhat'?s up next\b|\bwhat'?s after this\b",
  ).hasMatch(low)) {
    return const Question(kind: QuestionKind.whatsNext);
  }

  if (RegExp(
    r"\bwhat'?s (on|left|due|happening|planned|for today|on my list|on today)\b|"
    r'\bwhat is (on|left|due|planned)\b|\bwhats (on|left|due)\b|'
    r'\bwhat do i have\b|\bwhat should i do\b|'
    r"\banything (today|due|on|left|planned)\b|\bwhat'?s my day\b|"
    r"\bwhat do i need to do\b|\bwhat'?s on the (list|plate)\b|"
    r"\bwhat'?s left (today|for today|on my list)?\b",
  ).hasMatch(low)) {
    return const Question(kind: QuestionKind.today);
  }

  return null;
}
