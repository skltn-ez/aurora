/// The section cards on the Today page: "What's next", the task list
/// (Today and Coming up share it) and the habits slot.
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'plan_rows.dart';
import 'agenda_data.dart';
import 'event_sheet.dart';
import 'task_rows.dart';
import 'task_sheet.dart';
import 'today_format.dart';

/// A link-style text button used at the end of card headers.
Widget cardLink(
  BuildContext context, {
  required String label,
  required String semanticLabel,
  VoidCallback? onTap,
  bool? expanded,
}) {
  final AuroraTheme theme = AuroraTheme.of(context);
  final AuroraColors c = theme.colors;
  Widget button = AuroraPressable(
    onTap: onTap,
    semanticLabel: semanticLabel,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            label,
            style: theme.text.button15.copyWith(color: c.link),
          ),
        ),
      ),
    ),
  );
  if (expanded != null) {
    button = Semantics(expanded: expanded, child: button);
  }
  return button;
}

/// The "What's next" card: the next timed item, the one after it, and the
/// connect-a-calendar prompt when no calendar is linked.
class WhatsNextCard extends StatelessWidget {
  const WhatsNextCard({
    super.key,
    required this.plan,
    required this.settings,
    required this.noCalendars,
    required this.clock,
    required this.zone,
    this.onSeeAll,
    this.onOpenCalendars,
    this.onOpenItem,
    this.names = const <String, String>{},
  });

  final ({AgendaItem? next, AgendaItem? then}) plan;
  final Map<String, Setting> settings;
  final bool noCalendars;
  final AppClock clock;
  final String zone;
  final VoidCallback? onSeeAll;
  final VoidCallback? onOpenCalendars;
  final void Function(BuildContext context, AgendaItem item)? onOpenItem;

  /// Calendar id to name, for the line under an event.
  final Map<String, String> names;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AgendaItem? next = plan.next;
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 8, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  "What's next",
                  style: theme.text.title18.copyWith(color: c.ink),
                ),
              ),
              cardLink(
                context,
                label: 'See all',
                semanticLabel: 'See everything coming up',
                onTap: onSeeAll,
              ),
            ],
          ),
          if (next != null) ...<Widget>[
            AuroraPressable(
              onTap: () => (onOpenItem ?? openDefault)(context, next),
              semanticLabel: next.title,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            next.title,
                            style: theme.text.title21.copyWith(color: c.ink),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          height: 32,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.pill,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            whatsNextAhead(next, clock: clock, zone: zone),
                            style: theme.text.button15.copyWith(
                              color: c.onpill,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        whatsNextSub(next, settings: settings, names: names),
                        style: theme.text.body15.copyWith(color: c.mute),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (plan.then != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.track, width: 1)),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    whatsNextThen(plan.then!),
                    style: theme.text.body15.copyWith(color: c.ink),
                  ),
                ),
              ),
          ] else
            Padding(
              padding: const EdgeInsets.only(right: 6, bottom: 4),
              child: Text(
                'Nothing with a time is coming up.',
                style: theme.text.body16.copyWith(color: c.mute),
              ),
            ),
          if (noCalendars && onOpenCalendars != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AuroraPillButton(
                label: 'Connect a calendar',
                kind: AuroraPillButtonKind.soft,
                minHeight: 44,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                onPressed: onOpenCalendars,
              ),
            ),
        ],
      ),
    );
  }
}

void openDefault(BuildContext context, AgendaItem item) {
  // Fallback opener when the page does not pass [WhatsNextCard.onOpenItem].
  if (item.isEvent) {
    if (item.eventId != null) showEventSheet(context, item.eventId!);
  } else if (item.taskId != null) {
    showTaskSheet(context, taskId: item.taskId, day: item.day);
  }
}

/// The Today or Coming up card: a titled list of task occurrences. With
/// [showDay] the trailing label leads with the day; otherwise just the time.
class TaskListCard extends ConsumerWidget {
  const TaskListCard({
    super.key,
    required this.title,
    required this.items,
    required this.onToggle,
    this.today,
    this.showDay = false,
    this.showDayFor,
    this.emptyText,
    this.onAdd,
    this.headerAction,
    this.belowHeader,
    this.filterEmptyText,
  });

  final String title;
  final List<TaskOccurrence> items;
  final void Function(TaskOccurrence occurrence) onToggle;
  final String? today;
  final bool showDay;

  /// Per-row override for [showDay]: rows matching this show their day too
  /// (overdue Today rows), the rest follow [showDay].
  final bool Function(TaskOccurrence occurrence)? showDayFor;
  final String? emptyText;
  final VoidCallback? onAdd;

  /// A link-style action shown in the card head (for the Groups filter).
  final Widget? headerAction;

  /// Extra content below the title row (the filter chips).
  final Widget? belowHeader;

  /// Shown when [items] is empty because a filter matched nothing.
  final String? filterEmptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AppClock clock = ref.watch(appClockProvider);
    final Map<String, Setting> settings =
        ref.watch(settingsProvider).value ?? const <String, Setting>{};
    final String zone = defaultZone(settings, clock);
    final String todayKey = today ?? clock.today();
    final List<Bill> bills =
        ref.watch(allBillsProvider).value ?? const <Bill>[];
    final String currency = ref.watch(currencyProvider);
    final Map<String, TaskGroup> groups = <String, TaskGroup>{
      for (final TaskGroup g
          in ref.watch(groupsProvider).value ?? const <TaskGroup>[])
        g.id: g,
    };
    // A task turns late while the page is open.
    ref.watch(nowTickProvider);
    final List<TaskOccurrence> sorted = lateFirst(
      items,
      clock: clock,
      zone: zone,
      today: todayKey,
    );
    final bool isFilteredEmpty = sorted.isEmpty && filterEmptyText != null;
    final bool isRealEmpty =
        sorted.isEmpty && filterEmptyText == null && emptyText != null;
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    style: theme.text.title18.copyWith(color: c.ink),
                  ),
                ),
                if (headerAction case final Widget action)
                  Flexible(
                    flex: 2,
                    child: Align(
                      alignment: Alignment.centerRight,
                      heightFactor: 1,
                      child: action,
                    ),
                  ),
              ],
            ),
          ),
          ?belowHeader,
          if (isFilteredEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 14, right: 8),
              child: Text(
                filterEmptyText!,
                style: theme.text.body16.copyWith(color: c.mute),
              ),
            )
          else if (sorted.isNotEmpty)
            for (final TaskOccurrence o in sorted)
              _row(context, o, todayKey, zone, clock, bills, currency, groups)
          else if (isRealEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    emptyText!,
                    style: theme.text.body16.copyWith(color: c.mute),
                  ),
                  if (onAdd != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 6),
                      child: AuroraPillButton(
                        label: 'Add something',
                        minHeight: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        onPressed: onAdd,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    TaskOccurrence o,
    String todayKey,
    String zone,
    AppClock clock,
    List<Bill> bills,
    String currency,
    Map<String, TaskGroup> groups,
  ) {
    final Bill? bill = billForTask(bills, o.task.id);
    final bool isBill = bill != null;
    final bool late = taskIsLate(o, clock: clock, zone: zone, today: todayKey);
    final TaskGroup? group = groups[o.task.groupId];
    final String? billText = isBill
        ? billSub(bill, done: o.done, currency: currency)
        : null;
    final String sub = <String>[?group?.name, ?billText].join(', ');
    final String label = o.done
        ? 'Mark as not done: ${o.task.title}'
        : isBill
        ? 'Mark as paid: ${o.task.title}'
        : 'Mark as done: ${o.task.title}';
    return TaskRow(
      title: o.task.title,
      done: o.done,
      repeats: o.repeats,
      trailing: _trailing(o, todayKey),
      checkLabel: label,
      onToggle: () => onToggle(o),
      onOpen: () => showTaskSheet(context, taskId: o.task.id, day: o.day),
      isBill: isBill,
      late: late,
      sub: sub.isEmpty ? null : sub,
      groupColor: group?.color,
    );
  }

  String _trailing(TaskOccurrence o, String todayKey) {
    final String time = o.timeMinutes == null ? '' : clockText(o.timeMinutes!);
    final bool withDay = showDay || (showDayFor?.call(o) ?? false);
    if (withDay) {
      final String day = dayLabel(o.day, today: todayKey);
      return time.isEmpty ? day : '$day, $time';
    }
    if (time.isEmpty && o.day == todayKey) return 'Any time';
    return time;
  }
}

/// The habits slot: the card chrome around the widget the habits package
/// builds. Renders nothing itself when [child] is null.
class HabitsCard extends StatelessWidget {
  const HabitsCard({super.key, required this.child, this.onSeeAll});

  final Widget child;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 14),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Habits',
                  style: theme.text.title18.copyWith(color: c.ink),
                ),
              ),
              cardLink(
                context,
                label: 'See all',
                semanticLabel: 'See all habits',
                onTap: onSeeAll,
              ),
            ],
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}
