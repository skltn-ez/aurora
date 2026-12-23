/// The Today page: greeting, "What's next", today's tasks, the open
/// suggestion, the habits slot, the food/money summary cards and "Coming up".
library;

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/shared.dart';
import 'agenda_data.dart';
import 'calendar_names.dart';
import 'group_filter.dart';
import 'reminders_off_card.dart';
import 'today_actions.dart';
import 'today_cards.dart';
import 'today_format.dart';
import 'today_widgets.dart';

/// Today tab. [habitsSection] is the habits block built by the habits
/// package; when it is null nothing is drawn in its place.
class TodayPage extends ConsumerStatefulWidget {
  const TodayPage({
    super.key,
    this.onOpenAgenda,
    this.onOpenHabits,
    this.onOpenSettings,
    this.onOpenCalendars,
    this.onOpenFood,
    this.onOpenMoney,
    this.onOpenTalk,
    this.onOpenCamera,
    this.habitsSection,
    this.onAccept,
  });

  final VoidCallback? onOpenAgenda;
  final VoidCallback? onOpenHabits;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenCalendars;
  final VoidCallback? onOpenFood;
  final VoidCallback? onOpenMoney;
  final VoidCallback? onOpenTalk;
  final VoidCallback? onOpenCamera;
  final Widget? habitsSection;

  /// Called when a row-less suggestion's action is tapped. Until the
  /// suggestion engine exists the page cannot accept those itself, so the
  /// banner hides its action button when this is null.
  final void Function(Suggestion suggestion)? onAccept;

  @override
  ConsumerState<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends ConsumerState<TodayPage> {
  String _todayGroup = 'all';
  bool _todayGroupsOpen = false;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final AppClock clock = ref.watch(appClockProvider);
    ref.watch(todayKeyProvider);
    // Re-builds each minute, so "What's next" drops events as they end.
    ref.watch(nowTickProvider);
    final Map<String, String> names =
        ref.watch(calendarNamesProvider).value ?? const <String, String>{};
    final Map<String, Setting> settings =
        ref.watch(settingsProvider).value ?? const <String, Setting>{};
    final String today = clock.today();
    final String zone = defaultZone(settings, clock);

    final List<TaskOccurrence> occurrences =
        ref.watch(taskOccurrencesProvider).value ?? const <TaskOccurrence>[];
    final List<TaskOccurrence> open =
        ref.watch(openTasksProvider).value ?? const <TaskOccurrence>[];
    final List<AgendaItem> events =
        ref.watch(calendarItemsProvider).value ?? const <AgendaItem>[];
    final List<Suggestion> suggestions =
        ref.watch(openSuggestionsProvider).value ?? const <Suggestion>[];
    final FoodTotals food =
        ref.watch(todayFoodTotalsProvider).value ?? const FoodTotals.zero();
    final MonthBudget? budget = ref.watch(monthBudgetProvider).value;
    final Set<String> calendarSources =
        ref.watch(eventSourcesProvider).value ?? const <String>{};
    final Map<String, TaskGroup> groups = <String, TaskGroup>{
      for (final TaskGroup g
          in ref.watch(groupsProvider).value ?? const <TaskGroup>[])
        g.id: g,
    };

    // "What's next" merges timed tasks and events, next unfinished item first.
    final List<AgendaItem> plan = mergeAgendaItems(occurrences, events);
    final bool showNext = SettingsRepository.boolOf(
      settings,
      SettingKeys.showWhatsNext,
      fallback: true,
    );
    final ({AgendaItem? next, AgendaItem? then}) nx = showNext
        ? agendaPlan(plan, clock: clock, zone: zone)
        : (next: null, then: null);

    final ({List<TaskOccurrence> today, List<TaskOccurrence> later, int left})
    lists = todayAndComingUp(occurrences, open, today: today);
    final List<TaskOccurrence> todayItems = lists.today;
    final List<TaskOccurrence> laterItems = lists.later;
    final int leftCount = lists.left;

    final List<String> todayGroups = todayGroupIds(todayItems, groups);
    final bool canSort = showTodayGroupsButton(todayGroups);
    // Without the button there is no way back, so show everything.
    final String selectedGroup = resolveTodayGroupSelection(
      selected: _todayGroup,
      availableGroupIds: canSort ? todayGroups : const <String>[],
    );
    final bool sortOpen =
        canSort && (_todayGroupsOpen || selectedGroup != 'all');
    final String sortText = selectedGroup != 'all'
        ? 'Show all'
        : _todayGroupsOpen
        ? 'Hide groups'
        : 'Groups';
    final List<TaskOccurrence> visibleToday = visibleTodayTasks(
      todayItems,
      selectedGroup,
    );

    final Suggestion? suggestion = firstEnabledSuggestion(
      suggestions,
      settings,
    );
    final double kcalGoal = SettingsRepository.doubleOf(
      settings,
      SettingKeys.kcalGoal,
      fallback: 2100,
    );
    final String currency = ref.watch(currencyProvider);

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
          children: <Widget>[
            _header(context, clock, today, leftCount),
            const RemindersOffCard(),
            if (showNext) ...<Widget>[
              const SizedBox(height: 14),
              WhatsNextCard(
                plan: nx,
                settings: settings,
                noCalendars: calendarSources.isEmpty,
                clock: clock,
                zone: zone,
                onSeeAll: widget.onOpenAgenda,
                onOpenCalendars: widget.onOpenCalendars,
                onOpenItem: openAgendaItem,
                names: names,
              ),
            ],
            const SizedBox(height: 14),
            TaskListCard(
              title: 'Today',
              items: visibleToday,
              today: today,
              showDayFor: (TaskOccurrence o) => o.day != today,
              onToggle: (TaskOccurrence o) =>
                  toggleTaskOccurrence(context, ref, o),
              emptyText: todayItems.isEmpty
                  ? 'Nothing here yet. Say something like "remind me to call mum at 6" and it lands on this list.'
                  : null,
              filterEmptyText: todayItems.isNotEmpty && visibleToday.isEmpty
                  ? 'Nothing in this group today.'
                  : null,
              onAdd: widget.onOpenTalk,
              headerAction: canSort
                  ? cardLink(
                      context,
                      label: sortText,
                      semanticLabel: sortText,
                      expanded: sortOpen,
                      onTap: () {
                        setState(() {
                          if (selectedGroup != 'all') {
                            _todayGroup = 'all';
                            _todayGroupsOpen = false;
                          } else {
                            _todayGroupsOpen = !_todayGroupsOpen;
                          }
                        });
                      },
                    )
                  : null,
              belowHeader: sortOpen
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: GroupFilterChips(
                        options: groupFilterOptions(
                          groups: groups,
                          groupIds: todayGroups,
                        ),
                        selected: selectedGroup,
                        onSelected: (String id) {
                          setState(() {
                            _todayGroup = id;
                          });
                        },
                      ),
                    )
                  : null,
            ),
            if (suggestion != null) ...<Widget>[
              const SizedBox(height: 14),
              _suggestionCard(context, ref, suggestion),
            ],
            if (widget.habitsSection != null) ...<Widget>[
              const SizedBox(height: 14),
              HabitsCard(
                onSeeAll: widget.onOpenHabits,
                child: widget.habitsSection!,
              ),
            ],
            const SizedBox(height: 14),
            DaySummaryCards(
              kcalLeft: (kcalGoal - food.kcal).clamp(0, double.infinity),
              kcalEaten: food.kcal,
              kcalGoal: kcalGoal,
              moneyLeftMinor: budget?.leftMinor ?? 0,
              moneySpentMinor: budget?.spentMinor ?? 0,
              moneyBudgetMinor: budget?.budgetMinor ?? 0,
              currency: currency,
              onOpenFood: widget.onOpenFood,
              onOpenMoney: widget.onOpenMoney,
            ),
            if (laterItems.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              TaskListCard(
                title: 'Coming up',
                items: laterItems,
                today: today,
                showDay: true,
                onToggle: (TaskOccurrence o) =>
                    toggleTaskOccurrence(context, ref, o),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header(
    BuildContext context,
    AppClock clock,
    String today,
    int leftCount,
  ) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    final DateTime now = clock.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 0, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.only(right: 8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      greetingFor(now),
                      maxLines: 1,
                      style: theme.text.script38.copyWith(color: c.ink),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  // Two texts, so a narrow screen breaks before the count and
                  // never inside "2 to do".
                  child: Wrap(
                    children: <Widget>[
                      Text(
                        '${longDayLabel(today)}, ',
                        style: theme.text.body16.copyWith(color: c.mute),
                      ),
                      Text(
                        '$leftCount to do',
                        style: theme.text.body16.copyWith(color: c.mute),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          AuroraIconButton(
            icon: Icon(Icons.photo_camera_outlined, size: 24, color: c.ink),
            semanticLabel: 'Take a food photo',
            onPressed: widget.onOpenCamera,
          ),
          const SizedBox(width: 8),
          AuroraIconButton(
            icon: Icon(Icons.tune, size: 24, color: c.ink),
            semanticLabel: 'Settings',
            onPressed: widget.onOpenSettings,
          ),
        ],
      ),
    );
  }

  Widget _suggestionCard(
    BuildContext context,
    WidgetRef ref,
    Suggestion suggestion,
  ) {
    final Map<String, Object?>? payload = decodePayload(suggestion.payload);
    final bool canAct = payload?['rows'] is List || widget.onAccept != null;
    return SuggestionBanner(
      title: suggestion.title,
      body: suggestion.body,
      actionLabel: canAct ? (payload?['cta'] as String? ?? 'View') : null,
      onAction: canAct
          ? () => acceptSuggestion(
              context,
              ref,
              suggestion,
              payload,
              onAccept: widget.onAccept,
            )
          : null,
      dismissLabel: 'Dismiss suggestion',
      onDismiss: () => dismissSuggestion(ref, suggestion),
    );
  }
}
