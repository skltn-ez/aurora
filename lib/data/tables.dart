/// Drift table definitions for Aurora's database (schema version 6).
///
/// Conventions:
/// - ids are UUID-like text created in Dart.
/// - calendar days are `yyyy-MM-dd` text.
/// - moments are UTC ISO-8601 text plus an IANA zone name where the wall time
///   matters; `*Utc` columns hold the instant.
/// - money is integer minor units.
library;

import 'package:drift/drift.dart';

/// A group a task can be in, like "Study". Added in schema version 2.
class TaskGroups extends Table {
  TextColumn get id => text()();

  /// 1 to 20 characters, unique without regard to case.
  TextColumn get name => text()();

  /// ARGB colour, one of the seven group colours.
  IntColumn get color => integer()();
  IntColumn get position => integer().withDefault(const Constant(0))();
  TextColumn get createdAtUtc => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Task')
@TableIndex(name: 'tasks_day_idx', columns: {#day})
@TableIndex(name: 'tasks_done_idx', columns: {#done})
class Tasks extends Table {
  /// UUID-like id.
  TextColumn get id => text()();
  TextColumn get title => text()();

  /// Anchor day `yyyy-MM-dd`. For repeating tasks this is the first day the
  /// rule applies from; occurrences are expanded from it.
  TextColumn get day => text()();

  /// Wall-clock minute of day (0..1439) in [timeZone], null = no time.
  IntColumn get timeMinutes => integer().nullable()();

  /// IANA zone the wall time is read in. Null falls back to the settings zone.
  TextColumn get timeZone => text().nullable()();

  /// How many minutes before the start to remind. 0 = at the start.
  IntColumn get reminderLeadMinutes =>
      integer().withDefault(const Constant(0))();

  /// '', 'day', 'weekday' or 'week'.
  TextColumn get repeat => text().withDefault(const Constant(''))();

  /// The [TaskGroups] row this task is in, null for none. Not a foreign key:
  /// undoing an old change may name a group that is gone, which reads as none.
  TextColumn get groupId => text().nullable()();

  /// Done state for the [day] occurrence of a one-off task. Repeating tasks
  /// track completion per occurrence in [TaskCompletions].
  BoolColumn get done => boolean().withDefault(const Constant(false))();

  /// 'user' or 'aurora'.
  TextColumn get source => text().withDefault(const Constant('user'))();

  TextColumn get createdAtUtc => text()();
  TextColumn get updatedAtUtc => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Per-occurrence completion for repeating tasks.
@DataClassName('TaskCompletion')
class TaskCompletions extends Table {
  TextColumn get taskId =>
      text().references(Tasks, #id, onDelete: KeyAction.cascade)();
  TextColumn get day => text()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  TextColumn get atUtc => text().nullable()();

  @override
  Set<Column> get primaryKey => {taskId, day};
}

@DataClassName('Habit')
class Habits extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// 'check', 'count' or 'steps' (routine).
  TextColumn get kind => text()();

  /// Target amount for 'count' habits; null otherwise.
  IntColumn get goal => integer().nullable()();

  /// Unit for 'count' habits: 'glasses', 'pages', 'minutes', 'steps'...
  TextColumn get unit => text().nullable()();

  /// Comma-separated ISO weekdays (0 = Monday .. 6 = Sunday).
  TextColumn get weekdays =>
      text().withDefault(const Constant('0,1,2,3,4,5,6'))();

  /// Wall-clock minute of day for the reminder, null = none.
  IntColumn get reminderMinutes => integer().nullable()();
  TextColumn get timeZone => text().nullable()();

  /// Minutes between reminders on one day, null = one reminder a day. The
  /// first one is at [reminderMinutes].
  IntColumn get reminderEveryMinutes => integer().nullable()();

  /// Wall-clock minute of day after which repeats stop, null when there are
  /// no repeats.
  IntColumn get reminderUntilMinutes => integer().nullable()();

  /// True when progress is filled automatically (e.g. step counter).
  BoolColumn get auto => boolean().withDefault(const Constant(false))();

  /// Why the habit exists or how to keep it, at most 200 characters, trimmed.
  /// Added in schema version 4.
  TextColumn get note => text().withDefault(const Constant(''))();

  /// For 'count' habits: [goal] is the most a day may have, not a target.
  /// Added in schema version 4.
  BoolColumn get atMost => boolean().withDefault(const Constant(false))();

  /// Remind about long gaps between logs (repeating reminders only).
  /// Added in schema version 4.
  BoolColumn get gapNudge => boolean().withDefault(const Constant(true))();

  /// 'user' or 'aurora'.
  TextColumn get source => text().withDefault(const Constant('user'))();

  TextColumn get createdAtUtc => text()();
  TextColumn get updatedAtUtc => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Ordered steps of a routine ('steps') habit.
@DataClassName('HabitStep')
class HabitSteps extends Table {
  TextColumn get habitId =>
      text().references(Habits, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get body => text()();

  @override
  Set<Column> get primaryKey => {habitId, position};
}

/// What happened with a habit on a given day.
///
/// 'check': [value] is 0/1. 'count': [value] is the amount reached.
/// 'steps': [value] is the number of done steps and [doneSteps] is a
/// comma-separated list of step positions.
@DataClassName('HabitEntry')
@TableIndex(name: 'habit_entries_day_idx', columns: {#day})
class HabitEntries extends Table {
  TextColumn get habitId =>
      text().references(Habits, #id, onDelete: KeyAction.cascade)();
  TextColumn get day => text()();
  IntColumn get value => integer().withDefault(const Constant(0))();
  TextColumn get doneSteps => text().nullable()();
  TextColumn get atUtc => text()();

  @override
  Set<Column> get primaryKey => {habitId, day};
}

@DataClassName('Meal')
@TableIndex(name: 'meals_day_idx', columns: {#day})
class Meals extends Table {
  TextColumn get id => text()();
  TextColumn get day => text()();

  /// 'Breakfast', 'Lunch', 'Dinner', 'Snack' or free text.
  TextColumn get mealType => text().withDefault(const Constant(''))();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// 'user', 'aurora' or 'photo'.
  TextColumn get source => text().withDefault(const Constant('user'))();

  TextColumn get createdAtUtc => text()();
  TextColumn get updatedAtUtc => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('MealItem')
@TableIndex(name: 'meal_items_meal_idx', columns: {#mealId})
class MealItems extends Table {
  TextColumn get id => text()();
  TextColumn get mealId =>
      text().references(Meals, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();

  /// Per-serving nutrition. kcal is whole calories; macros are grams.
  IntColumn get kcal => integer().withDefault(const Constant(0))();
  RealColumn get proteinG => real().withDefault(const Constant(0))();
  RealColumn get carbsG => real().withDefault(const Constant(0))();
  RealColumn get fatG => real().withDefault(const Constant(0))();
  RealColumn get servings => real().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Category')
@TableIndex(name: 'categories_kind_idx', columns: {#kind})
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// 'expense' or 'income'.
  TextColumn get kind => text()();

  /// Optional monthly limit in minor units. Only expense categories use it.
  IntColumn get monthlyLimitMinor => integer().nullable()();

  /// True for the seeded categories, false for ones the user made.
  BoolColumn get builtin => boolean().withDefault(const Constant(false))();
  IntColumn get position => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('MoneyTransaction')
@TableIndex(name: 'transactions_day_idx', columns: {#day})
@TableIndex(name: 'transactions_month_idx', columns: {#day, #kind})
@TableIndex(name: 'transactions_category_idx', columns: {#categoryId})
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get day => text()();

  /// 'income' or 'expense'.
  TextColumn get kind => text()();

  /// Integer minor units, always positive; [kind] says the direction.
  IntColumn get amountMinor => integer()();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.restrict,
  )();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// 'user', 'aurora', 'bill'...
  TextColumn get source => text().withDefault(const Constant('user'))();

  TextColumn get createdAtUtc => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A bill the user has to pay. Paying one marks the linked task done and
/// writes the expense in a single change.
@DataClassName('Bill')
@TableIndex(name: 'bills_due_idx', columns: {#dueDay})
class Bills extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get dueDay => text()();

  /// The task that pays this bill, if any.
  TextColumn get taskId =>
      text().nullable().references(Tasks, #id, onDelete: KeyAction.setNull)();

  BoolColumn get settled => boolean().withDefault(const Constant(false))();
  TextColumn get settledAtUtc => text().nullable()();
  TextColumn get createdAtUtc => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// An event from a connected calendar account (read or synced).
@DataClassName('CalendarEvent')
@TableIndex(name: 'events_day_idx', columns: {#day})
@TableIndex(name: 'events_source_idx', columns: {#source, #externalId})
class CalendarEvents extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get day => text()();

  /// Wall-clock minutes in [timeZone]; null for all-day events.
  IntColumn get startMinutes => integer().nullable()();
  IntColumn get endMinutes => integer().nullable()();
  BoolColumn get allDay => boolean().withDefault(const Constant(false))();
  TextColumn get timeZone => text().nullable()();

  /// The calendar account this came from, e.g. 'google', 'phone'.
  TextColumn get source => text()();

  /// The event's id in that account; null for Aurora's own entries.
  TextColumn get externalId => text().nullable()();

  /// Minutes before start to remind, 0 = none.
  IntColumn get reminderLeadMinutes =>
      integer().withDefault(const Constant(0))();

  /// Where it is, as the calendar says. Follows every sync.
  TextColumn get location => text().nullable()();

  /// The place the user typed. Kept in Aurora, never written to a calendar,
  /// and shown instead of [location].
  TextColumn get ownLocation => text().nullable()();

  /// True when [ownLocation] is meant for every event with this title, so an
  /// event that syncs in later gets it too.
  BoolColumn get ownLocationAll => boolean().nullable()();

  TextColumn get createdAtUtc => text()();
  TextColumn get updatedAtUtc => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One message in the Talk conversation. [payload] holds the structured card
/// data (kind, ref, label, pending entry...) as JSON.
@DataClassName('ChatMessage')
class ChatMessages extends Table {
  TextColumn get id => text()();

  /// Increasing insertion order; ids are random so [atUtc] alone cannot
  /// order messages that share a timestamp.
  IntColumn get seq => integer()();
  TextColumn get atUtc => text()();

  /// 'me', 'aurora', 'text' or 'card'.
  TextColumn get who => text()();
  TextColumn get body => text().nullable()();

  /// For cards: 'item', 'habit', 'meal', 'spend'...
  TextColumn get kind => text().nullable()();
  TextColumn get payload => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A suggestion Aurora made (move the gym, plan mornings, weekend meals...).
@DataClassName('Suggestion')
@TableIndex(name: 'suggestions_state_idx', columns: {#state})
class Suggestions extends Table {
  TextColumn get id => text()();

  /// 'task', 'habit', 'food', 'money', 'calendar' or 'settings'.
  TextColumn get kind => text()();
  TextColumn get title => text()();
  TextColumn get body => text().withDefault(const Constant(''))();

  /// 'open', 'accepted' or 'dismissed'.
  TextColumn get state => text().withDefault(const Constant('open'))();

  /// Local day the suggestion is about, `yyyy-MM-dd`.
  TextColumn get day => text().nullable()();

  /// Structured details for applying the suggestion, as JSON.
  TextColumn get payload => text().nullable()();

  TextColumn get createdAtUtc => text()();
  TextColumn get decidedAtUtc => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A short fact about the user, kept on the phone. Saved only when the user
/// asks ("remember that...") or says yes to a noticed pattern.
@DataClassName('MemoryFact')
@TableIndex(name: 'memory_facts_topic_idx', columns: {#topic})
class MemoryFacts extends Table {
  /// UUID-like id.
  TextColumn get id => text()();

  /// The fact itself, at most 140 characters (enforced by MemoryRepository).
  /// Named `content` in Dart because a `text` getter would shadow drift's
  /// text() column builder; the SQL column stays `text`.
  TextColumn get content => text().named('text')();

  /// 'routine', 'food', 'money' or 'talk' (how the user likes to be talked to).
  TextColumn get topic => text()();

  /// 'user' (they said it) or 'noticed' (a pattern they agreed to).
  TextColumn get source => text()();

  /// Short readable provenance, e.g. 'You told me today'.
  TextColumn get sourceDetail => text().withDefault(const Constant(''))();

  /// The Talk message this came from, when there is one. Plain text, not a
  /// foreign key: the message may be gone while the fact stays.
  TextColumn get chatMessageId => text().nullable()();

  TextColumn get createdAtUtc => text()();
  TextColumn get updatedAtUtc => text()();

  /// When the fact was last picked for a request. Null = never used.
  TextColumn get lastUsedAtUtc => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A noticed pattern waiting for the user's yes or no. [key] is the
/// normalized fact text, so a declined pattern is never proposed again.
@DataClassName('MemoryProposal')
@TableIndex(name: 'memory_proposals_state_idx', columns: {#state})
@TableIndex(name: 'memory_proposals_key_idx', columns: {#key})
class MemoryProposals extends Table {
  /// UUID-like id.
  TextColumn get id => text()();

  /// The proposed fact; SQL column `text` (see MemoryFacts.content).
  TextColumn get content => text().named('text')();
  TextColumn get topic => text()();

  /// Normalized fact text (see normalizeMemoryText).
  TextColumn get key => text()();

  /// 'pending', 'accepted', 'declined' or 'reverted' (an undone accept that
  /// could not go back to pending because another proposal was waiting).
  TextColumn get state => text().withDefault(const Constant('pending'))();
  TextColumn get sourceDetail => text().withDefault(const Constant(''))();
  TextColumn get chatMessageId => text().nullable()();
  TextColumn get createdAtUtc => text()();
  TextColumn get decidedAtUtc => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A thing the user is saving up for. Added in schema version 5.
@DataClassName('Wish')
class Wishes extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get priceMinor => integer()();

  /// 'time' (uses [targetMonth]) or 'amount' (uses [monthlyMinor]).
  TextColumn get plan => text()();
  TextColumn get targetMonth => text().nullable()();
  IntColumn get monthlyMinor => integer().nullable()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get createdAtUtc => text()();

  /// Day it was bought, `yyyy-MM-dd`; null while still saving.
  TextColumn get doneDay => text().nullable()();
  IntColumn get paidMinor => integer().nullable()();

  /// The expense written when it cost more than was saved. Not a foreign
  /// key: the expense can be deleted while the bought wish stays.
  TextColumn get expenseTransactionId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Money set aside for a wish (or, without a wish, a month correction).
@DataClassName('WishEntry')
@TableIndex(name: 'wish_entries_wish_idx', columns: {#wishId})
@TableIndex(name: 'wish_entries_month_idx', columns: {#month})
class WishEntries extends Table {
  TextColumn get id => text()();

  /// Null for a correction that only adjusts one month ("kept").
  TextColumn get wishId =>
      text().nullable().references(Wishes, #id, onDelete: KeyAction.cascade)();

  /// Negative when taken back or returned to the budget.
  IntColumn get amountMinor => integer()();

  /// The budget month this entry counts against, `yyyy-MM`.
  TextColumn get month => text()();
  TextColumn get day => text()();
  TextColumn get madeAtUtc => text()();

  /// True for "Saved already": its money never touches the monthly budget.
  BoolColumn get start => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Typed key/value settings. [type] is 'string', 'int', 'double' or 'bool';
/// [value] holds the canonical text form. API keys never live here.
@DataClassName('Setting')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get type => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// The change log behind Analytics and Undo.
@DataClassName('ChangeLog')
@TableIndex(name: 'change_log_day_idx', columns: {#day})
@TableIndex(name: 'change_log_seq_idx', columns: {#seq})
class ChangeLogs extends Table {
  TextColumn get id => text()();

  /// Monotonic ordering, assigned inside the writing transaction.
  IntColumn get seq => integer()();

  /// When the change happened: UTC instant plus the local day it belongs to.
  TextColumn get atUtc => text()();
  TextColumn get day => text()();
  TextColumn get zone => text()();

  /// 'user' or 'aurora'.
  TextColumn get who => text()();

  /// 'task', 'habit', 'food', 'money', 'calendar', 'settings' or 'memory'.
  TextColumn get kind => text()();

  /// The readable sentence shown in Analytics, e.g. "Finished Gym".
  TextColumn get summary => text()();

  /// JSON map of target -> before snapshot (null = did not exist).
  TextColumn get beforeState => text().nullable()();

  /// JSON map of target -> after snapshot (null = was deleted).
  TextColumn get afterState => text().nullable()();

  /// False while change tracking is off: kept for Undo, hidden from history.
  BoolColumn get visible => boolean().withDefault(const Constant(true))();
  BoolColumn get undone => boolean().withDefault(const Constant(false))();

  /// The change this row undid, if it is an undo row.
  TextColumn get undoOf => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One per row that is or was online: the local copy of what the server has.
/// [pk] is the JSON list of primary key values, [sent] a hash of the last
/// text sent or received. Added in schema version 6.
@DataClassName('SyncMark')
class SyncMarks extends Table {
  TextColumn get tbl => text()();
  TextColumn get pk => text()();
  IntColumn get stamp => integer()();
  BoolColumn get dirty => boolean().withDefault(const Constant(false))();
  TextColumn get sent => text().nullable()();

  /// The highest stamp of this row known to be online. An older version is
  /// never taken from there again. Added in schema version 7.
  IntColumn get seen => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {tbl, pk};
}

/// Whether changes are being followed for Aurora online, and the last stamp
/// handed out. One row, id = 1. Added in schema version 6.
@DataClassName('SyncStateRow')
class SyncState extends Table {
  IntColumn get id => integer()();
  BoolColumn get following => boolean().withDefault(const Constant(false))();
  BoolColumn get applying => boolean().withDefault(const Constant(false))();
  IntColumn get lastStamp => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Which entity targets a change-log row touched, so Undo can tell whether a
/// later change already moved the same thing.
@DataClassName('ChangeTarget')
@TableIndex(name: 'change_targets_target_idx', columns: {#target})
class ChangeTargets extends Table {
  TextColumn get changeId =>
      text().references(ChangeLogs, #id, onDelete: KeyAction.cascade)();
  TextColumn get target => text()();

  @override
  Set<Column> get primaryKey => {changeId, target};
}
