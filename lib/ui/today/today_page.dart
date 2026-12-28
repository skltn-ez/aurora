/// The Today page: greeting, "What's next", today's tasks, the open
/// suggestion, the habits slot, the food/money summary cards and "Coming up".
library;

import 'dart:async';
import 'dart:math';

import 'package:aurora/app_providers.dart';
import 'package:aurora/data/data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../agent/checkins/checkin_action.dart';
import '../shared/shared.dart';
import 'agenda_data.dart';
import 'calendar_names.dart';
import 'change_sheet.dart';
import 'greetings.dart';
import 'group_filter.dart';
import 'plan_rows.dart';
import 'reminders_off_card.dart';
import 'today_actions.dart';
import 'today_cards.dart';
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
    this.greetingRandom,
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

  /// Fixes the greeting pick in tests; production uses a fresh random order.
  final Random? greetingRandom;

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

  late final Random _greetingRandom = widget.greetingRandom ?? Random();
  String? _greetingWritten;
  GreetingState? _greetingState;
  _GreetingInputs? _greetingInputs;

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
    final AsyncValue<Map<String, Setting>> settingsAsync = ref.watch(
      settingsProvider,
    );
    final Map<String, Setting> settings =
        settingsAsync.value ?? const <String, Setting>{};
    final String today = clock.today();
    final String zone = defaultZone(settings, clock);
    final AsyncValue<List<TaskOccurrence>> occurrencesAsync = ref.watch(
      taskOccurrencesProvider,
    );
    final List<TaskOccurrence> occurrences =
        occurrencesAsync.value ?? const <TaskOccurrence>[];
    final AsyncValue<List<TaskOccurrence>> openAsync = ref.watch(
      openTasksProvider,
    );
    final List<TaskOccurrence> open =
        openAsync.value ?? const <TaskOccurrence>[];
    final AsyncValue<List<Bill>> billsAsync = ref.watch(openBillsProvider);
    final List<Bill> openBills = billsAsync.value ?? const <Bill>[];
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

    // The greeting follows the phone's clock, the day's list and the day of
    // the week. While anything is still loading it stays on the plain line
    // and nothing is remembered.
    final DateTime now = clock.now();
    final bool greetingLoading =
        !occurrencesAsync.hasValue ||
        !openAsync.hasValue ||
        !billsAsync.hasValue ||
        !settingsAsync.hasValue;
    final String userName =
        SettingsRepository.stringOf(settings, SettingKeys.userName) ?? '';
    final bool playful = SettingsRepository.boolOf(
      settings,
      SettingKeys.playfulGreetings,
      fallback: true,
    );
    final String storedGreeting =
        SettingsRepository.stringOf(settings, SettingKeys.greetingState) ?? '';
    final GreetingState greetingMemory = GreetingState.decode(storedGreeting);
    final Set<String> todayTaskIds = <String>{
      for (final TaskOccurrence o in todayItems) o.task.id,
    };
    final bool pendingLateOrBill =
        todayItems.any(
          (TaskOccurrence o) =>
              !o.done &&
              (o.day.compareTo(today) < 0 ||
                  taskIsLate(o, clock: clock, zone: zone, today: today)),
        ) ||
        openBills.any(
          (Bill b) => b.taskId != null && todayTaskIds.contains(b.taskId),
        );
    final int doneCount = todayItems.where((TaskOccurrence o) => o.done).length;
    final GreetingResolution greeting = resolveGreeting(
      now: now,
      name: userName,
      playful: playful,
      loading: greetingLoading,
      itemCount: todayItems.length,
      doneCount: doneCount,
      pendingLateOrBill: pendingLateOrBill,
      memory: greetingMemory,
      random: _greetingRandom,
    );
    _greetingState = greeting.state;
    _greetingInputs = _GreetingInputs(
      now: now,
      name: userName,
      playful: playful,
      loading: greetingLoading,
      itemCount: todayItems.length,
      doneCount: doneCount,
      pendingLateOrBill: pendingLateOrBill,
      memory: greetingMemory,
    );
    final GreetingState? chosen = greeting.state;
    if (chosen != null) {
      final String encoded = chosen.encode();
      if (encoded != storedGreeting && encoded != _greetingWritten) {
        _greetingWritten = encoded;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(
            saveGreetingState(ref.read(databaseProvider), encoded).catchError((
              Object _,
            ) {
              _greetingWritten = null;
            }),
          );
        });
      }
    }

    if (LaptopLayout.of(context)) {
      return Scaffold(
        backgroundColor: c.ground,
        body: AuroraLaptopScroll(
          sections: <AuroraColumnSection>[
            AuroraColumnSection(
              _header(context, today, leftCount, greeting, laptop: true),
              wide: true,
            ),
            const AuroraColumnSection(RemindersOffCard()),
            if (showNext)
              AuroraColumnSection(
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
              ),
            AuroraColumnSection(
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
            ),
            if (suggestion != null)
              AuroraColumnSection(_suggestionCard(context, ref, suggestion)),
            if (widget.habitsSection != null)
              AuroraColumnSection(
                HabitsCard(
                  onSeeAll: widget.onOpenHabits,
                  child: widget.habitsSection!,
                ),
              ),
            AuroraColumnSection(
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
            ),
            if (laterItems.isNotEmpty)
              AuroraColumnSection(
                TaskListCard(
                  title: 'Coming up',
                  items: laterItems,
                  today: today,
                  showDay: true,
                  onToggle: (TaskOccurrence o) =>
                      toggleTaskOccurrence(context, ref, o),
                ),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.ground,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
          children: <Widget>[
            _header(context, today, leftCount, greeting),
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
    String today,
    int leftCount,
    GreetingResolution greeting, {
    bool laptop = false,
  }) {
    final AuroraTheme theme = AuroraTheme.of(context);
    final AuroraColors c = theme.colors;
    return Padding(
      padding: laptop
          ? const EdgeInsets.fromLTRB(6, 0, 0, 18)
          : const EdgeInsets.fromLTRB(6, 0, 0, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _greeting(context, greeting),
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
          if (!laptop) ...<Widget>[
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
        ],
      ),
    );
  }

  Widget _greeting(BuildContext context, GreetingResolution greeting) {
    final Widget line = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Align(
        alignment: Alignment.centerLeft,
        child: GreetingTitle(text: greeting.text),
      ),
    );
    if (!greeting.interactive) {
      return Semantics(
        container: true,
        header: true,
        label: greeting.text,
        excludeSemantics: true,
        child: line,
      );
    }
    return Semantics(
      container: true,
      header: true,
      button: true,
      label: greeting.text,
      hint: 'Shows another greeting',
      onTap: _nextGreeting,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _nextGreeting,
        child: line,
      ),
    );
  }

  void _nextGreeting() {
    final _GreetingInputs? inputs = _greetingInputs;
    if (inputs == null || !inputs.playful || inputs.loading) return;
    final GreetingResolution next = resolveGreeting(
      now: inputs.now,
      name: inputs.name,
      playful: inputs.playful,
      loading: inputs.loading,
      itemCount: inputs.itemCount,
      doneCount: inputs.doneCount,
      pendingLateOrBill: inputs.pendingLateOrBill,
      memory: _greetingState ?? inputs.memory,
      random: _greetingRandom,
      advance: true,
    );
    final GreetingState? state = next.state;
    if (state == null) return;
    _greetingState = state;
    final String encoded = state.encode();
    _greetingWritten = encoded;
    unawaited(saveGreetingState(ref.read(databaseProvider), encoded));
  }

  Widget _suggestionCard(
    BuildContext context,
    WidgetRef ref,
    Suggestion suggestion,
  ) {
    final Map<String, Object?>? payload = decodePayload(suggestion.payload);
    final bool canAct =
        payload?['rows'] is List ||
        (checkInActionOf(payload) is OpenDay
            ? widget.onOpenAgenda != null
            : widget.onAccept != null);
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
              onOpenAgenda: widget.onOpenAgenda,
            )
          : null,
      dismissLabel: 'Dismiss suggestion',
      onDismiss: () => dismissSuggestion(ref, suggestion),
    );
  }
}

/// The script greeting: one line where it fits, up to two lines with an
/// ellipsis for a long name. It follows the phone's text size but shrinks
/// just enough to avoid being cut on a narrow phone at a large scale.
class GreetingTitle extends StatelessWidget {
  const GreetingTitle({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final AuroraTheme theme = AuroraTheme.of(context);
    // Measured and drawn with the very same style, or a line that just fits
    // when measured is cut off when drawn.
    final TextStyle style = DefaultTextStyle.of(context).style.merge(
      theme.text.script38.copyWith(color: theme.colors.ink, height: 1.1),
    );
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final TextDirection direction = Directionality.of(context);
    final double baseSize = greetingFontSize(text).toDouble();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        double size = scaler.scale(baseSize);
        final double floor = scaler.scale(12).clamp(12, 24).toDouble();
        for (int i = 0; i < 14; i++) {
          final TextPainter painter = TextPainter(
            text: TextSpan(
              text: text,
              style: style.copyWith(fontSize: size),
            ),
            maxLines: 2,
            textDirection: direction,
          )..layout(maxWidth: constraints.maxWidth);
          if (!painter.didExceedMaxLines) break;
          final double next = (size * 0.88).floorToDouble();
          if (next <= floor) {
            size = floor;
            break;
          }
          size = next;
        }
        return Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: style.copyWith(fontSize: size),
          textScaler: TextScaler.noScaling,
        );
      },
    );
  }
}

/// The values the header needs to move to the next greeting when tapped.
class _GreetingInputs {
  const _GreetingInputs({
    required this.now,
    required this.name,
    required this.playful,
    required this.loading,
    required this.itemCount,
    required this.doneCount,
    required this.pendingLateOrBill,
    required this.memory,
  });

  final DateTime now;
  final String name;
  final bool playful;
  final bool loading;
  final int itemCount;
  final int doneCount;
  final bool pendingLateOrBill;
  final GreetingState memory;
}
