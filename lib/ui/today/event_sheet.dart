/// The event sheet: title and when, reminder lead, the "Keep it in"
/// calendar picker when sync allows moving, a source note and Done.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'agenda_data.dart';
import 'reminder_picker.dart';
import 'sheet_bits.dart';
import 'today_toast.dart';

/// Opens the event sheet for [eventId]. Edits save when Done or the sheet
/// closes, through [CalendarRepository.upsertEvent].
Future<void> showEventSheet(BuildContext context, String eventId) {
  return showAuroraBottomSheet<void>(
    context: context,
    semanticLabel: 'Event',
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
  String? _home;
  bool _loaded = false;
  bool _saving = false;
  CalendarEvent? _event;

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
    final Set<String> sources =
        ref.watch(eventSourcesProvider).value ?? const <String>{};
    if (event != null && !_loaded) {
      _loaded = true;
      _lead = event.reminderLeadMinutes;
      _home = event.source;
    }
    _event = event;

    final String? syncWay = SettingsRepository.stringOf(
      settings,
      SettingKeys.calendarSyncWay,
    );
    final bool syncBetween = SettingsRepository.boolOf(
      settings,
      SettingKeys.calendarSyncBetween,
      fallback: false,
    );
    final bool canMove =
        syncWay == 'both' && !syncBetween && sources.length > 1;
    final List<String> homes = sources.toList()..sort();

    return SheetPopGuard(
      controller: _close,
      onClose: _save,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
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
          if (event != null && event.startMinutes != null) ...<Widget>[
            const SizedBox(height: 16),
            const SheetLabel('Remind me this early'),
            ReminderLeadPicker(
              value: _lead ?? event.reminderLeadMinutes,
              startMinutes: event.startMinutes,
              onChanged: (int m) => setState(() => _lead = m),
            ),
          ],
          if (canMove && homes.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            const SheetLabel('Keep it in'),
            SheetChipRow(
              children: <Widget>[
                for (final String home in homes)
                  SheetChip(
                    label: sourceLabel(home),
                    selected: home == (_home ?? event?.source),
                    semanticLabel: 'Keep it in ${sourceLabel(home)}',
                    onTap: () => setState(() => _home = home),
                  ),
              ],
            ),
          ],
          if (event != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _note(
                  event,
                  syncWay: syncWay,
                  syncBetween: syncBetween,
                  sources: sources,
                ),
                style: theme.text.body15.copyWith(color: c.mute),
              ),
            ),
          const SizedBox(height: 16),
          AuroraPillButton(
            label: 'Done',
            expanded: true,
            minHeight: 56,
            onPressed: _close.close,
          ),
        ],
      ),
    );
  }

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

  /// The quiet source note, following the design's calendar rules.
  String _note(
    CalendarEvent event, {
    required String? syncWay,
    required bool syncBetween,
    required Set<String> sources,
  }) {
    final String from = sourceLabel(event.source);
    if (syncWay != 'both') {
      return 'From $from. Change it there, because I only read your calendar.';
    }
    if (syncBetween && sources.length > 1) {
      final List<String> names = sources.map(sourceLabel).toList()..sort();
      return 'Copied in ${names.join(' and ')}.';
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
    final int lead = _lead ?? event.reminderLeadMinutes;
    final String home = _home ?? event.source;
    if (lead == event.reminderLeadMinutes && home == event.source) {
      return true;
    }
    _saving = true;
    try {
      await ref
          .read(calendarRepositoryProvider)
          .upsertEvent(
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
