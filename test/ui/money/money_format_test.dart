import 'package:aurora/ui/money/money_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseAmount', () {
    test('reads grouped and decimal text without floats', () {
      expect(parseAmount('1,200.50'), isA<AmountOk>());
      expect((parseAmount('1,200.50') as AmountOk).minor, 120050);
      expect((parseAmount('450') as AmountOk).minor, 45000);
      expect((parseAmount('12.5') as AmountOk).minor, 1250);
      expect((parseAmount(' 7 ') as AmountOk).minor, 700);
    });

    test('reads South Asian grouping', () {
      expect((parseAmount('1,00,000') as AmountOk).minor, 10000000);
      expect((parseAmount('12,34,567.50') as AmountOk).minor, 123456750);
      expect((parseAmount('1,23,45,678') as AmountOk).minor, 1234567800);
    });

    test('rejects misplaced commas', () {
      for (final String bad in <String>['1,2,3', '12,50', '1,23,4567']) {
        expect(parseAmount(bad), isA<AmountError>(), reason: bad);
      }
    });

    test('rejects zero, negative and unreadable text', () {
      for (final String bad in <String>[
        '',
        '   ',
        '0',
        '0.00',
        '-5',
        '\u22125',
        'abc',
        '1.234',
        '12,34',
        'Rs 100',
      ]) {
        expect(parseAmount(bad), isA<AmountError>(), reason: bad);
      }
    });
  });

  group('formatMinor', () {
    test('groups thousands and keeps paise', () {
      expect(formatMinor(145000), 'Rs 1,450');
      expect(formatMinor(145050), 'Rs 1,450.50');
      expect(formatMinor(-500), '-Rs 5');
      expect(formatMinor(1200, currency: '\$'), '\$12');
    });

    test('formatWhole drops paise', () {
      expect(formatWhole(145050), 'Rs 1,450');
      expect(formatWhole(50000), 'Rs 500');
    });
  });

  group('days', () {
    test('formatLongDay and formatRelativeDay', () {
      expect(formatLongDay('2025-12-22'), 'Monday 22 December');
      expect(formatRelativeDay('2025-12-22', '2025-12-22'), 'Today');
      expect(formatRelativeDay('2025-12-21', '2025-12-22'), 'Yesterday');
      expect(formatRelativeDay('2025-12-20', '2025-12-22'), '20 December');
    });

    test('month edges', () {
      expect(lastDayOfMonth('2025-12-22'), '2025-12-31');
      expect(lastDayOfMonth('2025-02-10'), '2025-02-28');
      expect(endOfMonthLabel('2025-12-22'), '31 December');
    });
  });
}
