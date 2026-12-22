import 'package:aurora/data/data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// One stored copy of an event in calendar [source].
Future<CalendarEvent> _copy(
  Env env, {
  required String source,
  String title = 'Study group',
  String day = '2025-12-23',
  int? start = 600,
  int? end = 660,
  int lead = 0,
  String? timeZone,
}) => env.calendar.upsertEvent(
  title: title,
  day: day,
  startMinutes: start,
  endMinutes: end,
  timeZone: timeZone,
  source: source,
  externalId: 'x-$source-$title-$day-$start',
  reminderLeadMinutes: lead,
);

/// Berlin is one hour ahead in winter, everything else is UTC.
class _BerlinZone extends ZoneResolver {
  const _BerlinZone();

  @override
  int offsetMinutes(String zone, DateTime utc) =>
      zone == 'Europe/Berlin' ? 60 : 0;
}

void main() {
  late Env env;

  setUp(() => env = Env());
  tearDown(() => env.close());

  group('watchComingUp merges copies', () {
    test('seven copies in seven calendars show as one event', () async {
      final rows = <CalendarEvent>[];
      for (var i = 1; i <= 7; i++) {
        rows.add(await _copy(env, source: '$i', lead: i == 3 ? 15 : 0));
      }
      final items = await env.calendar.watchComingUp(days: 3).first;
      expect(items, hasLength(1));
      final item = items.single;
      expect(item.eventIds, unorderedEquals([for (final r in rows) r.id]));
      expect(item.sourceCalendarIds, [for (var i = 1; i <= 7; i++) '$i']);
      expect(item.reminderLeadMinutes, 15);
      // Rows stay in the database; only the listing merged them.
      expect(await env.db.select(env.db.calendarEvents).get(), hasLength(7));
    });

    test('the shown row is the lowest id, whatever the insert order', () async {
      final ids = <String>[];
      for (final source in ['7', '2', '5', '1']) {
        ids.add((await _copy(env, source: source)).id);
      }
      final item = (await env.calendar.watchComingUp(days: 3).first).single;
      final lowest = (ids..sort()).first;
      expect(item.eventId, lowest);
      expect(item.eventIds.first, lowest);
    });

    test('one calendar holding the event twice is still one event', () async {
      await _copy(env, source: '1');
      await _copy(env, source: '1', title: 'study   GROUP');
      final items = await env.calendar.watchComingUp(days: 3).first;
      expect(items, hasLength(1));
      expect(items.single.sourceCalendarIds, ['1']);
    });

    test('two different events at the same time stay two', () async {
      await _copy(env, source: '1', title: 'Study group');
      await _copy(env, source: '2', title: 'Dentist');
      final items = await env.calendar.watchComingUp(days: 3).first;
      expect(items, hasLength(2));
    });

    test('same title, different end stays two', () async {
      await _copy(env, source: '1', end: 660);
      await _copy(env, source: '2', end: 720);
      final items = await env.calendar.watchComingUp(days: 3).first;
      expect(items, hasLength(2));
    });

    test('the same event in two time zones is one event', () async {
      // 10:00 in Berlin is 09:00 UTC; the UTC copy starts at 09:00.
      final env = Env(zones: const _BerlinZone());
      addTearDown(env.close);
      await _copy(
        env,
        source: '1',
        start: 600,
        end: 660,
        timeZone: 'Europe/Berlin',
      );
      await _copy(env, source: '2', start: 540, end: 600, timeZone: 'UTC');
      final items = await env.calendar.watchComingUp(days: 3).first;
      expect(items, hasLength(1));
    });

    test('the merge does not depend on the row order', () async {
      await _copy(env, source: '1', title: 'Gym');
      await _copy(env, source: '2', title: 'Gym');
      await _copy(env, source: '3', title: 'Lunch');
      final a = await env.calendar.watchComingUp(days: 3).first;

      final env2 = Env();
      addTearDown(env2.close);
      await _copy(env2, source: '3', title: 'Lunch');
      await _copy(env2, source: '2', title: 'Gym');
      await _copy(env2, source: '1', title: 'Gym');
      final b = await env2.calendar.watchComingUp(days: 3).first;

      expect(
        [for (final i in a) i.sourceCalendarIds],
        [for (final i in b) i.sourceCalendarIds],
      );
      expect([for (final i in a) i.title], [for (final i in b) i.title]);
    });
  });

  group('reminder lead of a merged event', () {
    test('changing it changes every copy, in one change-log entry', () async {
      final rows = <CalendarEvent>[];
      for (var i = 1; i <= 3; i++) {
        rows.add(await _copy(env, source: '$i', lead: i == 1 ? 5 : 0));
      }
      final before = (await env.db.select(env.db.changeLogs).get()).length;

      await env.calendar.setReminderLeadForGroup(rows.first.id, 30);

      final after = await env.db.select(env.db.calendarEvents).get();
      expect(after.map((e) => e.reminderLeadMinutes), everyElement(30));
      final changes = (await env.db.select(env.db.changeLogs).get()).length;
      expect(changes - before, 1);
    });

    test('a different event keeps its own lead', () async {
      final gym = await _copy(env, source: '1', title: 'Gym', lead: 10);
      await _copy(env, source: '2', title: 'Lunch', lead: 0);
      await env.calendar.setReminderLeadForGroup(gym.id, 45);
      final lunch = (await env.db.select(env.db.calendarEvents).get())
          .firstWhere((e) => e.title == 'Lunch');
      expect(lunch.reminderLeadMinutes, 0);
    });

    test('sameEventRows lists the copies, and nothing else', () async {
      final first = await _copy(env, source: '1');
      await _copy(env, source: '2');
      await _copy(env, source: '3', title: 'Other');
      final rows = await env.calendar.sameEventRows(first.id);
      expect(rows, hasLength(2));
      expect(await env.calendar.sameEventRows('missing'), isEmpty);
    });
  });
}
