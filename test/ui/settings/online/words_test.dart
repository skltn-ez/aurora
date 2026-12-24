import 'dart:math';

import 'package:aurora/ui/settings/online/words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('there are exactly 2,048 different simple words', () {
    expect(onlineWords, hasLength(2048));
    expect(onlineWords.toSet(), hasLength(2048));
    final RegExp pattern = RegExp(r'^[a-z]{4,7}$');
    for (final String word in onlineWords) {
      expect(pattern.hasMatch(word), isTrue, reason: word);
    }
  });

  test('no two words in the list sound the same', () {
    const List<List<String>> pairs = <List<String>>[
      <String>['blue', 'blew'],
      <String>['bear', 'bare'],
      <String>['brake', 'break'],
      <String>['cell', 'sell'],
      <String>['cite', 'sight', 'site'],
      <String>['dear', 'deer'],
      <String>['fair', 'fare'],
      <String>['flower', 'flour'],
      <String>['hair', 'hare'],
      <String>['hall', 'haul'],
      <String>['hear', 'here'],
      <String>['hole', 'whole'],
      <String>['idle', 'idol'],
      <String>['knight', 'night'],
      <String>['mail', 'male'],
      <String>['meat', 'meet'],
      <String>['pair', 'pear'],
      <String>['plain', 'plane'],
      <String>['poor', 'pour'],
      <String>['right', 'write'],
      <String>['sail', 'sale'],
      <String>['scene', 'seen'],
      <String>['stake', 'steak'],
      <String>['steal', 'steel'],
      <String>['tail', 'tale'],
      <String>['their', 'there'],
      <String>['threw', 'through'],
      <String>['wait', 'weight'],
      <String>['waist', 'waste'],
      <String>['weak', 'week'],
      <String>['wear', 'where'],
      <String>['which', 'witch'],
      <String>['wood', 'would'],
    ];
    final Set<String> set = onlineWords.toSet();
    for (final List<String> pair in pairs) {
      final int found = pair.where(set.contains).length;
      expect(found, lessThanOrEqualTo(1), reason: pair.join(' / '));
    }
  });

  test('Suggest one picks five different words from the list', () {
    final List<String> picked = suggestOnlinePassphrase(Random(7)).split(' ');
    expect(picked, hasLength(5));
    expect(picked.toSet(), hasLength(5));
    for (final String word in picked) {
      expect(onlineWords, contains(word));
    }
  });
}
