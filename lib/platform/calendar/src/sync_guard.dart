part of 'sync.dart';

/// A [CalendarNative] that reads through to [_inner] and refuses every write.
/// [CalendarSync] wraps its handle in this while calendar writing is off, so
/// no code path can change a phone calendar, whatever the settings say.
class ReadOnlyCalendarNative implements CalendarNative {
  ReadOnlyCalendarNative(this._inner);

  final CalendarNative _inner;

  static StateError _refused() =>
      StateError('Calendar writes are switched off in this build.');

  @override
  Future<String> permissionState() => _inner.permissionState();

  @override
  Future<List<NativeCalendar>> listCalendars() => _inner.listCalendars();

  @override
  Future<List<NativeEventInstance>> readEvents({
    required List<String> calendarIds,
    required int fromMs,
    required int toMs,
  }) => _inner.readEvents(calendarIds: calendarIds, fromMs: fromMs, toMs: toMs);

  @override
  Future<NativeEventInstance?> readEvent(int eventId) =>
      _inner.readEvent(eventId);

  @override
  Future<int> insertEvent(EventWrite write) => throw _refused();

  @override
  Future<void> updateEvent(
    int eventId,
    EventWrite write, {
    bool updateRule = false,
  }) => throw _refused();

  @override
  Future<void> deleteEvent(int eventId) => throw _refused();

  @override
  Future<void> deleteOccurrence(
    int eventId,
    int originalBeginMs, {
    required bool allDay,
  }) => throw _refused();

  @override
  Future<int> updateOccurrence(
    int eventId,
    int originalBeginMs,
    EventWrite write, {
    required bool originalAllDay,
  }) => throw _refused();
}
