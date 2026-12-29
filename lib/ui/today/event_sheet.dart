/// The event sheet: title and when, the place, details from the calendar,
/// reminder lead, the "Keep it in" calendar picker when sync allows moving, a
/// source note and Done.
library;

import 'dart:async';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../shared/shared.dart';
import 'agenda_data.dart';
import 'calendar_names.dart';
import 'event_details.dart';
import 'reminder_picker.dart';
import 'sheet_bits.dart';
import 'today_format.dart';
import 'today_toast.dart';

/// Opens the event sheet for [eventId]. Edits save when Done or the sheet
/// closes, through [CalendarRepository.upsertEvent].
Future<void> showEventSheet(BuildContext context, String eventId) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Event',
    bodyScrolls: false,
    builder: (BuildContext sheetContext) =>
        _EventSheet(pageContext: context, eventId: eventId),
  );
}

class _EventSheet extends ConsumerStatefulWidget {
  const _EventSheet({required this.pageContext, required this.eventId});

  /// The page under the sheet, for toasts that must outlive the sheet.
  final BuildContext pageContext;
  final String eventId;

  @override
  ConsumerState<_EventSheet> createState() => _EventSheetState();
}

class _EventSheetState extends ConsumerState<_EventSheet> {
  final SheetCloseController _close = SheetCloseController();

  int? _lead;

  /// The lead the stored copies of this event had when the sheet opened.
  int? _groupLead;
  String? _home;
  bool _loaded = false;
  bool _saving = false;
  CalendarEvent? _event;

  final TextEditingController _placeText = TextEditingController();

  /// The place part as it was when the sheet opened.
  EventPlace? _place;
  bool _placeForAll = false;
  bool _allNotes = false;

  @override
  void dispose() {
    _placeText.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final Map<String, Setting> settings =
        ref.watch(settingsProvider).value ?? const <String, Setting>{};
    final AppClock clock = ref.watch(appClockProvider);
    final String today = clock.today();

    final CalendarEvent? event = ref
        .watch(eventSheetProvider(widget.eventId))
        .value;
    final int? groupLead = ref
        .watch(eventGroupLeadProvider(widget.eventId))
        .value;
    final Map<String, String> names =
        ref.watch(calendarNamesProvider).value ?? const <String, String>{};
    final bool writesOn = ref.watch(calendarWritesEnabledProvider);
    final Set<String> sources =
        ref.watch(eventSourcesProvider).value ?? const <String>{};
    if (event != null && groupLead != null && !_loaded) {
      _loaded = true;
      // The lead of the whole event: the longest one among its copies.
      _groupLead = groupLead;
      _lead = groupLead;
      _home = event.source;
    }
    _event = event;
    final EventPlace? place = ref
        .watch(eventPlaceProvider(widget.eventId))
        .value;
    if (place != null && _place == null) {
      _place = place;
      _placeForAll = place.forAll;
      _placeText.text = place.own ?? place.calendar ?? '';
    }
    final String? externalId = event?.externalId;
    final EventDetails? details = event == null || externalId == null
        ? null
        : ref
              .watch(
                eventDetailsProvider((
                  source: event.source,
                  externalId: externalId,
                )),
              )
              .value;

    final String? syncWay = SettingsRepository.stringOf(
      settings,
      SettingKeys.calendarSyncWay,
    );
    final bool syncBetween = SettingsRepository.boolOf(
      settings,
      SettingKeys.calendarSyncBetween,
      fallback: false,
    );
    // No "Keep it in" while writing is off.
    final bool canMove =
        writesOn && syncWay == 'both' && !syncBetween && sources.length > 1;
    final List<String> homes = sources.toList()..sort();

    return SheetPopGuard(
      controller: _close,
      onClose: _save,
      child: AuroraSheetBody(
        header: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    event?.title ?? '',
                    style: theme.text.title24.copyWith(color: c.ink),
                  ),
                  if (event != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        _when(event, today: today),
                        style: theme.text.body15.copyWith(color: c.mute),
                      ),
                    ),
                ],
              ),
            ),
            SheetCloseButton(onPressed: _close.close),
          ],
        ),
        footer: AuroraPillButton(
          label: 'Done',
          expanded: true,
          minHeight: 56,
          onPressed: _close.close,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (event != null) ...<Widget>[
              ..._placePart(c),
              ..._detailsPart(theme, event, details, names),
            ],
            if (event != null && event.startMinutes != null) ...<Widget>[
              const SheetLabel('Remind me this early'),
              ReminderLeadPicker(
                value: _lead ?? event.reminderLeadMinutes,
                startMinutes: event.startMinutes,
                onChanged: (int m) => setState(() => _lead = m),
              ),
              const SizedBox(height: 16),
            ],
            if (canMove && homes.isNotEmpty) ...<Widget>[
              const SheetLabel('Keep it in'),
              SheetChipRow(
                children: <Widget>[
                  for (final String home in homes)
                    SheetChip(
                      label: calendarNameOf(home, names),
                      selected: home == (_home ?? event?.source),
                      semanticLabel:
                          'Keep it in ${calendarNameOf(home, names)}',
                      onTap: () => setState(() => _home = home),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            if (event != null)
              Text(
                _note(
                  event,
                  writesOn: writesOn,
                  syncWay: syncWay,
                  syncBetween: syncBetween,
                  sources: sources,
                  names: names,
                ),
                style: theme.text.body15.copyWith(color: c.mute),
              ),
          ],
        ),
      ),
    );
  }

  /// The place field, a way to open it, and how many events it is for.
  List<Widget> _placePart(AuroraColors c) {
    final String text = _placeText.text.trim();
    final String? link = webLinkIn(text);
    return <Widget>[
      const SheetLabel('Place'),
      AuroraTextField(
        controller: _placeText,
        hintText: 'Add a place',
        semanticLabel: 'Place',
        enabled: _place != null,
        minLines: 1,
        maxLines: 3,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        textInputAction: TextInputAction.done,
        prefix: Icon(Icons.place_outlined, size: 20, color: c.mute),
        onChanged: (_) => setState(() {}),
      ),
      if (text.isNotEmpty)
        _OpenLink(
          label: link == null ? 'Open in Maps' : 'Open ${_hostOf(link)}',
          uri: link == null
              ? Uri.https('www.google.com', '/maps/search/', <String, String>{
                  'api': '1',
                  'query': text,
                })
              : Uri.parse(link),
        ),
      if (text.isNotEmpty && (_place?.sameTitle ?? 0) > 1) ...<Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            SheetChip(
              label: 'Just this one',
              selected: !_placeForAll,
              semanticLabel: 'Use this place for just this event',
              onTap: () => setState(() => _placeForAll = false),
            ),
            SheetChip(
              label: 'All with this name',
              selected: _placeForAll,
              semanticLabel: 'Use this place for all events with this name',
              onTap: () => setState(() => _placeForAll = true),
            ),
          ],
        ),
      ],
      const SizedBox(height: 16),
    ];
  }

  /// Date and length, calendars, repeats, and the notes.
  List<Widget> _detailsPart(
    AuroraTheme theme,
    CalendarEvent event,
    EventDetails? details,
    Map<String, String> names,
  ) {
    final AuroraColors c = theme.colors;
    final String length = lengthText(event.startMinutes, event.endMinutes);
    final String? repeats = details?.repeats;
    final String? notes = details?.notes;
    final String? link = webLinkIn(notes);
    final bool long =
        notes != null &&
        (notes.length > 280 || '\n'.allMatches(notes).length > 5);
    return <Widget>[
      const SheetLabel('Details'),
      _DetailRow(
        icon: Icons.schedule,
        text: <String>[
          longDayLabel(event.day),
          if (length.isNotEmpty) length,
        ].join(', '),
      ),
      if (repeats != null) _DetailRow(icon: Icons.repeat, text: repeats),
      _DetailRow(
        icon: Icons.calendar_today_outlined,
        text: calendarNameOf(event.source, names),
      ),
      const SizedBox(height: 10),
      if (notes != null) ...<Widget>[
        const SheetLabel('Notes'),
        Text(
          notes,
          maxLines: long && !_allNotes ? 6 : null,
          overflow: long && !_allNotes ? TextOverflow.ellipsis : null,
          style: theme.text.body15.copyWith(color: c.ink),
        ),
        if (long)
          _SheetLink(
            label: _allNotes ? 'Show less' : 'Show all',
            onTap: () => setState(() => _allNotes = !_allNotes),
          ),
        if (link != null)
          _OpenLink(label: 'Open ${_hostOf(link)}', uri: Uri.parse(link)),
        const SizedBox(height: 16),
      ],
    ];
  }

  static String _hostOf(String link) => Uri.parse(link).host;

  /// `Friday 3 October, 10:00 to 10:45 am` style line under the title.
  String _when(CalendarEvent event, {required String today}) {
    final String day = event.day == today
        ? 'Today'
        : dayLabel(event.day, today: today);
    final int? start = event.startMinutes;
    if (start == null) return day;
    final int? end = event.endMinutes;
    final String span = end == null || end <= start
        ? clockText(start)
        : '${clockText(start)} to ${clockText(end)}';
    return '$day, $span';
  }

  /// The quiet note under the sheet. While writing is off it is the read-only
  /// note; otherwise it follows the design's calendar rules.
  String _note(
    CalendarEvent event, {
    required bool writesOn,
    required String? syncWay,
    required bool syncBetween,
    required Set<String> sources,
    required Map<String, String> names,
  }) {
    if (!writesOn) {
      final String typed = _placeText.text.trim();
      return typed.isEmpty || typed == _place?.calendar
          ? calendarReadOnlyNote
          : '$calendarReadOnlyNote Your place stays in Aurora.';
    }
    final String from = calendarNameOf(event.source, names);
    if (syncWay != 'both') {
      return 'From $from. Change it there, because I only read your calendar.';
    }
    if (syncBetween && sources.length > 1) {
      final List<String> copies = sources.toList()..sort();
      return 'Copied in ${calendarNamesText(copies, names)}.';
    }
    if (sources.length > 1) {
      return 'Picking another calendar moves the event there.';
    }
    return 'From $from.';
  }

  Future<bool> _save() async {
    if (_saving) return false;
    final CalendarEvent? event = _event;
    if (event == null) return true;
    final int current = _groupLead ?? event.reminderLeadMinutes;
    final int lead = _lead ?? current;
    final String home = _home ?? event.source;
    final bool leadChanged = lead != current;
    final bool homeChanged = home != event.source;
    // What the user typed. The calendar's own place is not theirs, unless
    // they want it on every event with this name.
    final EventPlace? place = _place;
    final String typed = _placeText.text.trim();
    final bool forAll = _placeForAll && typed.isNotEmpty;
    final String? own = typed.isEmpty || (typed == place?.calendar && !forAll)
        ? null
        : typed;
    final bool placeChanged =
        place != null && (own != place.own || forAll != place.forAll);
    if (!leadChanged && !homeChanged && !placeChanged) return true;
    _saving = true;
    try {
      final CalendarRepository repo = ref.read(calendarRepositoryProvider);
      // The reminder time applies to every stored copy of this event.
      if (leadChanged) {
        await repo.setReminderLeadForGroup(event.id, lead, who: 'user');
      }
      if (placeChanged) {
        // Clearing a place that was for all clears it for all.
        await repo.setOwnLocation(event.id, own, everyOne: _placeForAll);
      }
      if (homeChanged) {
        await repo.upsertEvent(
          id: event.id,
          title: event.title,
          day: event.day,
          startMinutes: event.startMinutes,
          endMinutes: event.endMinutes,
          allDay: event.allDay,
          timeZone: event.timeZone,
          source: home,
          externalId: event.externalId,
          reminderLeadMinutes: lead,
          who: 'user',
        );
      }
    } catch (_) {
      if (widget.pageContext.mounted) {
        showTodayToast(
          widget.pageContext,
          message: 'Could not save that event',
        );
      }
    } finally {
      _saving = false;
    }
    return true;
  }
}

/// One line of the Details part, with a small icon.
class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: ExcludeSemantics(child: Icon(icon, size: 18, color: c.mute)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: theme.text.body15.copyWith(color: c.ink)),
          ),
        ],
      ),
    );
  }
}

/// A text link with a full-size tap area.
class _SheetLink extends StatelessWidget {
  const _SheetLink({
    required this.label,
    required this.onTap,
    this.semanticLabel,
  });

  final String label;
  final String? semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    return AuroraPressable(
      semanticLabel: semanticLabel ?? label,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            label,
            style: theme.text.link.copyWith(color: theme.colors.link),
          ),
        ),
      ),
    );
  }
}

/// A link that leaves Aurora, for a map or a web page.
class _OpenLink extends StatelessWidget {
  const _OpenLink({required this.label, required this.uri});

  final String label;
  final Uri uri;

  @override
  Widget build(BuildContext context) => _SheetLink(
    label: label,
    semanticLabel: '$label, leaves Aurora',
    onTap: () =>
        unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
  );
}
