/// Food lookup index for the local agent: the built-in table plus any foods
/// the user added themselves.
library;

import 'food_table.dart';
import 'models.dart';

class FoodIndex {
  FoodIndex(List<FoodEntry> extras) {
    for (final FoodEntry entry in builtInFoods) {
      _entries[_normalize(entry.name)] = entry;
    }
    for (final FoodEntry entry in extras) {
      _entries[_normalize(entry.name)] = entry;
    }
  }

  final Map<String, FoodEntry> _entries = <String, FoodEntry>{};

  int get length => _entries.length;

  static String _normalize(String value) {
    return value
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'^[^a-z0-9]+|[^a-z0-9]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  List<String> _singularCandidates(String word) {
    final List<String> candidates = <String>[];
    if (word.length > 4 && word.endsWith('ies')) {
      candidates.add('${word.substring(0, word.length - 3)}y');
    }
    if (word.length > 3 && word.endsWith('es')) {
      candidates.add(word.substring(0, word.length - 2));
    }
    if (word.length > 2 && word.endsWith('s') && !word.endsWith('ss')) {
      candidates.add(word.substring(0, word.length - 1));
    }
    return candidates;
  }

  FoodEntry? lookup(String phrase) {
    final String norm = _normalize(phrase);
    if (norm.isEmpty) {
      return null;
    }
    final FoodEntry? direct = _entries[norm];
    if (direct != null) {
      return direct;
    }
    final List<String> words = norm.split(' ');
    if (words.isNotEmpty) {
      final String last = words.last;
      for (final String candidate in _singularCandidates(last)) {
        final String joined = <String>[
          ...words.sublist(0, words.length - 1),
          candidate,
        ].join(' ');
        final FoodEntry? found = _entries[joined];
        if (found != null) {
          return found;
        }
      }
    }
    return null;
  }

  /// Words that may sit next to a known food without changing what it is:
  /// "a hot coffee", "fresh pizza", "a plate of rice". Anything else around
  /// a match means the whole name is something else ("dragon fruit smoothie
  /// bowl" is not "smoothie").
  static const Set<String> _plainWords = <String>{
    'a',
    'an',
    'the',
    'of',
    'plate',
    'plates',
    'fresh',
    'hot',
    'small',
    'large',
    'big',
    'little',
    'new',
    'plain',
    'extra',
    'real',
    'genuine',
    'warm',
    'nice',
    'good',
    'special',
    'today',
    'tonight',
    'glass',
    'glasses',
    'cup',
    'cups',
    'bowl',
    'bowls',
    'piece',
    'pieces',
    'slice',
    'slices',
    'bottle',
    'bottles',
    'box',
    'boxes',
    'packet',
    'packets',
    'serving',
    'servings',
    'handful',
    'spoon',
    'spoons',
    'scoop',
    'scoops',
    'can',
    'cans',
    'tin',
    'tins',
    'jug',
    'mug',
    'mugs',
    'half',
    'quarter',
  };

  FoodEntry? matchWithin(String phrase) {
    final FoodEntry? exact = lookup(phrase);
    if (exact != null) {
      return exact;
    }
    final String norm = _normalize(phrase);
    if (norm.isEmpty) {
      return null;
    }
    final List<String> words = norm.split(' ');
    final int maxLength = words.length < 4 ? words.length : 4;
    for (int length = maxLength; length >= 1; length--) {
      for (int start = words.length - length; start >= 0; start--) {
        final String candidate = words.sublist(start, start + length).join(' ');
        final FoodEntry? found = lookup(candidate);
        if (found == null) {
          continue;
        }
        var edgesPlain = true;
        bool plain(String word) =>
            _plainWords.contains(word) ||
            RegExp(r'^\d+(?:[.,/]\d+)?$').hasMatch(word);
        for (int i = 0; i < start && edgesPlain; i++) {
          edgesPlain = plain(words[i]);
        }
        for (int i = start + length; i < words.length && edgesPlain; i++) {
          edgesPlain = plain(words[i]);
        }
        if (edgesPlain) {
          return found;
        }
      }
    }
    return null;
  }
}
