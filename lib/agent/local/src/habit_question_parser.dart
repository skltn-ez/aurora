/// Built-in questions about one habit: "how many coffees today", "how much
/// water have I had", "am I over my coffee limit", "how is my coffee habit
/// going". They are answered from the database and never change anything.
library;

import 'habit_names.dart';
import 'models.dart';

/// Money, food and calorie words: such a question is not about a habit.
final RegExp _notAboutHabits = RegExp(
  r'\b(?:spent|spend|spending|money|budget|cost|costs|paid|pay|price|rs|'
  r'rupees?|dollars?|bills?|income|calories?|kcal|protein|carbs?|food|meals?)\b',
);

final RegExp _howManyStart = RegExp(r'^how\s+(?:many|much)\b');

final RegExp _overQuestion = RegExp(
  r'\b(?:am|was)\s+i\s+(?:still\s+|going\s+)?'
  r'(?:over|above|past|under|within)\b',
);

final RegExp _goingQuestion = RegExp(
  r"^how(?:'s|\s+is|\s+are|\s+am\s+i\s+doing\s+with|\s+am\s+i\s+getting\s+on\s+with)\b",
);

final RegExp _notAboutNow = RegExp(
  r'\b(?:should|can|could|may|too\s+(?:much|many)|yesterday|tomorrow|'
  r'weeks?|months?|years?|ago|last|monday|tuesday|wednesday|thursday|friday|'
  r'saturday|sunday)\b',
);

final RegExp _goingWord = RegExp(r'\b(?:going|doing|today)\b');

final RegExp _howManyAfter = RegExp(
  r'^(?:today|so\s+far)\b|'
  r'\bhave\s+i\s+(?:had|drunk|done|logged)\b|'
  r'\bdid\s+i\s+(?:have|drink|do)\b',
);

/// A question about one of [habitNames], or null when the sentence is not
/// such a question. The habit must be named in the sentence.
HabitQuestion? parseHabitQuestion(String text, List<String> habitNames) {
  final String low = text
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[?!.]+$'), '');
  if (low.isEmpty || habitNames.isEmpty) return null;
  if (_notAboutHabits.hasMatch(low) || _notAboutNow.hasMatch(low)) return null;
  final HabitQuestionKind? kind = _kindOf(low);
  if (kind == null) return null;
  final String? habit = habitNamedIn(low, habitNames);
  if (habit == null) return null;
  if (kind == HabitQuestionKind.going && !_goingWord.hasMatch(low)) {
    return null;
  }
  if (kind == HabitQuestionKind.howMany &&
      !_howManyEnding(_afterHabit(low, habit))) {
    return null;
  }
  return HabitQuestion(habit: habit, kind: kind);
}

HabitQuestionKind? _kindOf(String low) {
  if (_overQuestion.hasMatch(low)) return HabitQuestionKind.over;
  if (_goingQuestion.hasMatch(low)) return HabitQuestionKind.going;
  if (_howManyStart.hasMatch(low)) return HabitQuestionKind.howMany;
  return null;
}

bool _howManyEnding(String after) {
  final String rest = after.trim();
  if (rest.isEmpty) return true;
  return _howManyAfter.hasMatch(rest);
}

/// The words after [habit] in [low], or '' when the name is not there.
String _afterHabit(String low, String habit) {
  final List<RegExpMatch> matches = RegExp(r'[a-z0-9]+')
      .allMatches(low)
      .toList();
  final List<String> nameWords = RegExp(r'[a-z0-9]+')
      .allMatches(habit.toLowerCase())
      .map((Match m) => m.group(0)!)
      .toList();
  if (nameWords.isEmpty || matches.length < nameWords.length) return '';
  int end = -1;
  for (var i = 0; i + nameWords.length <= matches.length; i++) {
    var same = true;
    for (var j = 0; j < nameWords.length; j++) {
      if (!habitWordMatches(matches[i + j].group(0)!, nameWords[j])) {
        same = false;
        break;
      }
    }
    if (same) end = matches[i + nameWords.length - 1].end;
  }
  if (end < 0) return '';
  return low.substring(end).trim();
}
