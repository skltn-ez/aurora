import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

const UtcZoneResolver _utc = UtcZoneResolver();

/// Berlin is UTC+1 in these tests, New York is UTC-5.
const FixedOffsetZoneResolver _zones = FixedOffsetZoneResolver({
  'Europe/Berlin': 60,
  'America/New_York': -300,
  'UTC': 0,
});

EventSpan _span({
  String title = 'Study group',
  String day = '2025-12-23',
  int? start = 600,
  int? end = 660,
  bool allDay = false,
  String? zone = 'UTC',
}) => EventSpan(
  title: title,
  day: day,
  startMinutes: start,
  endMinutes: end,
  allDay: allDay,
  timeZone: zone,
);

String _key(EventSpan s, {ZoneResolver zones = _zones}) =>
    sameEventKey(s, zones: zones, defaultZone: 'UTC');

void main() {
  group('normalizedEventTitle', () {
    test('trims, ignores case and collapses repeated spaces', () {
      expect(normalizedEventTitle('  Study   Group '), 'study group');
      expect(normalizedEventTitle('STUDY\tGROUP'), 'study group');
    });
  });

  group('sameEventKey', () {
    test('equal title, start, end and all-day are one event', () {
      expect(_key(_span()), _key(_span(title: '  STUDY  group ')));
    });

    test('a different end is not the same event', () {
      expect(_key(_span()), isNot(_key(_span(end: 720))));
    });

    test('a different start is not the same event', () {
      expect(_key(_span()), isNot(_key(_span(start: 630))));
    });

    test('a different title is not the same event', () {
      expect(_key(_span()), isNot(_key(_span(title: 'Study group 2'))));
    });

    test('a different day is not the same event', () {
      expect(_key(_span()), isNot(_key(_span(day: '2025-12-24'))));
    });

    test('all-day and timed rows are never the same event', () {
      expect(
        _key(_span(allDay: true, start: null, end: null)),
        isNot(_key(_span())),
      );
    });

    test('the same moment in two time zones is one event', () {
      // 10:00 in Berlin is 09:00 UTC.
      final berlin = _span(
        day: '2025-12-23',
        start: 600,
        end: 660,
        zone: 'Europe/Berlin',
      );
      final utc = _span(day: '2025-12-23', start: 540, end: 600, zone: 'UTC');
      expect(_key(berlin), _key(utc));
    });

    test('a different instant in another zone is not the same event', () {
      final berlin = _span(start: 600, end: 660, zone: 'Europe/Berlin');
      final utc = _span(start: 600, end: 660, zone: 'UTC');
      expect(_key(berlin), isNot(_key(utc)));
    });

    test('a missing zone uses the default zone', () {
      final none = _span(zone: null);
      final utc = _span(zone: 'UTC');
      expect(_key(none), _key(utc));
    });

    test('an event without an end counts as 30 minutes', () {
      expect(_key(_span(end: null)), _key(_span(end: 630)));
      expect(_key(_span(end: null)), isNot(_key(_span(end: 660))));
    });

    test('an end past midnight is exact', () {
      final a = _span(day: '2025-12-23', start: 1380, end: 1440 + 30);
      final b = _span(day: '2025-12-23', start: 1380, end: 1440 + 30);
      final c = _span(day: '2025-12-23', start: 1380, end: 30);
      expect(_key(a), _key(b));
      expect(_key(a), isNot(_key(c)));
    });

    test('all-day rows compare by day and end', () {
      final a = _span(allDay: true, start: null, end: 1440);
      final b = _span(
        allDay: true,
        start: null,
        end: 1440,
        title: 'study group',
      );
      final c = _span(allDay: true, start: null, end: 1440, day: '2025-12-24');
      expect(_key(a), _key(b));
      expect(_key(a), isNot(_key(c)));
    });
  });

  group('groupSameEvents', () {
    /// Seven copies of one event in seven calendars, plus two other events
    /// at the same time, and one with the same title but another end.
    List<({String id, EventSpan span})> sample() => [
      for (var i = 1; i <= 7; i++)
        (
          id: 'row$i',
          span: _span(title: i.isEven ? 'STUDY group' : 'Study group'),
        ),
      (id: 'other', span: _span(title: 'Dentist')),
      (id: 'lunch', span: _span(title: 'Lunch', start: 600, end: 690)),
      (id: 'longer', span: _span(end: 720)),
    ];

    test('seven copies are one group, and other events stay apart', () {
      final groups = groupSameEvents<({String id, EventSpan span})>(
        sample(),
        spanOf: (e) => e.span,
        idOf: (e) => e.id,
        zones: _zones,
        defaultZone: 'UTC',
      );
      expect(groups, hasLength(4));
      final copies = groups.firstWhere((g) => g.length == 7);
      expect(
        [for (final e in copies) e.id],
        [for (var i = 1; i <= 7; i++) 'row$i'],
      );
    });

    test('the groups do not depend on the input order', () {
      List<List<String>> ids(List<({String id, EventSpan span})> input) => [
        for (final g in groupSameEvents<({String id, EventSpan span})>(
          input,
          spanOf: (e) => e.span,
          idOf: (e) => e.id,
          zones: _zones,
          defaultZone: 'UTC',
        ))
          [for (final e in g) e.id],
      ];
      final forward = ids(sample());
      final backward = ids(sample().reversed.toList());
      expect(backward, forward);
    });

    test('an empty input gives no groups', () {
      expect(
        groupSameEvents<({String id, EventSpan span})>(
          const [],
          spanOf: (e) => e.span,
          idOf: (e) => e.id,
          zones: _utc,
          defaultZone: 'UTC',
        ),
        isEmpty,
      );
    });
  });

  group('eventIsOver', () {
    final DateTime nine = DateTime.utc(2025, 12, 23, 9);

    test('an event that has ended is over', () {
      expect(
        eventIsOver(
          _span(start: 480, end: 540),
          now: nine,
          zones: _utc,
          defaultZone: 'UTC',
        ),
        isTrue,
      );
    });

    test('an event that has started but not ended is not over', () {
      expect(
        eventIsOver(
          _span(start: 510, end: 570),
          now: nine,
          zones: _utc,
          defaultZone: 'UTC',
        ),
        isFalse,
      );
    });

    test('an event with no end is over 30 minutes after it starts', () {
      expect(
        eventIsOver(
          _span(start: 511, end: null),
          now: nine,
          zones: _utc,
          defaultZone: 'UTC',
        ),
        isFalse,
      );
      expect(
        eventIsOver(
          _span(start: 480, end: null),
          now: nine,
          zones: _utc,
          defaultZone: 'UTC',
        ),
        isTrue,
      );
    });
  });
}
