/// Turns one parsed result into steps: actions to run or answers to show.
///
/// Reads the database to match names, but writes nothing. Words the user
/// said, and stored titles, are compared as data only.
library;

import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/assistant/actions.dart';
import 'package:aurora/assistant/answers.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/cards.dart';
import 'package:aurora/assistant/group_words.dart';
import 'package:aurora/assistant/habit_state.dart';
import 'package:aurora/assistant/matching.dart';
import 'package:aurora/assistant/timer_state.dart';
import 'package:aurora/data/data.dart' hide MealItem;
import 'package:drift/drift.dart';

part 'planner_habits.dart';
part 'planner_lists.dart';
part 'planner_tasks.dart';
part 'planner_timers.dart';
part 'planner_wishes.dart';

sealed class Step {
  const Step();
}

/// A plain answer, with an optional button and chips to tap next.
final class SayStep extends Step {
  const SayStep(this.text, {this.action, this.suggestions = const <String>[]});

  final String text;
  final TextAction? action;
  final List<String> suggestions;
}

/// A readable list answer: the words kept for speech and history, and the
/// heading and rows the Talk screen draws.
final class ListStep extends Step {
  const ListStep({required this.text, required this.list});

  final String text;
  final TalkList list;
}

/// A write, or a card that asks first.
final class ActStep extends Step {
  const ActStep(this.action, {this.fromService = false});

  final AssistantAction action;
  final bool fromService;
}

/// "Undo the last change": takes back the newest card still held here.
final class UndoLastStep extends Step {
  const UndoLastStep();
}

/// "Did you mean ...?": asks before doing the same request on the item that
/// sounds like the one named. Tapping the title or saying yes runs
/// [original] again with the item's real title.
final class AskCorrectionStep extends Step {
  const AskCorrectionStep({required this.original, required this.title});

  final LocalAgentResult original;
  final String title;

  String get question => 'Did you mean "$title"?';
}

/// "Remind me tonight": asks for the title and keeps the time for the answer.
final class AskTitleStep extends Step {
  const AskTitleStep({
    required this.day,
    this.timeMinutes,
    this.groupId,
    this.groupName,
  });

  final String day;
  final int? timeMinutes;
  final String? groupId;
  final String? groupName;
}

/// "Set a timer": asks for a length and keeps the name for the answer.
final class AskTimerLengthStep extends Step {
  const AskTimerLengthStep({
    required this.name,
    this.question = 'How long should the timer be?',
  });

  final String name;
  final String question;
}

/// One timer a question can name.
final class TimerPick {
  const TimerPick(this.id, this.name);

  final String id;
  final String name;
}

/// "Which timer": asks which one and keeps the change for the answer.
final class AskTimerPickStep extends Step {
  const AskTimerPickStep({
    required this.kind,
    required this.seconds,
    required this.question,
    required this.timers,
  });

  final TimerChangeKind kind;
  final int seconds;
  final String question;
  final List<TimerPick> timers;
}

/// "What's the price of the new phone?": keeps what was already said.
final class AskWishPriceStep extends Step {
  const AskWishPriceStep({required this.name, this.months, this.monthlyMinor});

  final String name;
  final int? months;
  final int? monthlyMinor;

  String get question {
    final String said = name.isEmpty
        ? name
        : name[0].toLowerCase() + name.substring(1);
    return "What's the price of the $said?";
  }
}

/// "How long do you want to take?": keeps the name and price.
final class AskWishDurationStep extends Step {
  const AskWishDurationStep({required this.name, required this.priceMinor});

  final String name;
  final int priceMinor;

  String get question =>
      'How long do you want to take? You can also give me an amount for '
      'each month.';
}

/// One wish a question or a money move can name.
final class WishPick {
  const WishPick(this.id, this.name);

  final String id;
  final String name;
}

/// "Which wish": asks which one and keeps the change or the question.
final class AskWishPickStep extends Step {
  const AskWishPickStep({
    required this.question,
    required this.wishes,
    this.amountMinor = 0,
    this.back = false,
    this.questionOnly = false,
  });

  final String question;
  final List<WishPick> wishes;
  final int amountMinor;
  final bool back;
  final bool questionOnly;
}

const String suggestionText =
    'Try "remind me to ...", "I had ...", "spent ... on ...", '
    '"every day ..." or "remember that ...".';

/// The answer when a message like "mark it done" names more than one thing,
/// or nothing the recent messages mentioned.
const String whichOneAnswer = 'Which one should I mark as done?';

/// The answer when a question's service reply was empty and nothing was
/// allowed to change.
const String onlyLookedAnswer =
    'I only looked, and changed nothing. Ask me again in other words.';

/// The answer for one change that alters nothing.
String alreadySetAnswer(String title) => '"$title" is already set like that.';

/// The answer for a food Aurora has no calories for when a service can read
/// photos.
const String unknownFoodWithReader =
    "I don't know that one yet. Tap the camera and show me the plate, and "
    "I'll count it.";

/// The answer for a food Aurora has no calories for when nobody can read
/// photos yet.
const String unknownFoodWithoutReader =
    "I don't know that one yet. With an AI key, added in Settings, I can "
    'work it out.';

class Planner {
  Planner({
    required this.db,
    required this.ctx,
    required this.tasks,
    required this.habits,
    required this.food,
    required this.money,
    required this.wishes,
    required this.memory,
    required this.calendar,
    required this.answers,
    required this.currency,
    required this.groups,
    this.hasPhotoReader,
    this.sentAt,
  });

  final AuroraDatabase db;
  final AppClock ctx;
  final TaskRepository tasks;
  final HabitRepository habits;
  final FoodRepository food;
  final MoneyRepository money;
  final WishRepository wishes;
  final MemoryRepository memory;
  final CalendarRepository calendar;
  final Answers answers;
  final String currency;
  final GroupRepository groups;

  /// Whether a photo can be read right now. Null means no photo reader.
  final Future<bool> Function()? hasPhotoReader;

  /// When the message was sent, so a timer counts from then.
  final DateTime? sentAt;

  late final TimerRepository timers = TimerRepository(db, ctx);

  String get _today => ctx.today();

  /// [unchanged] collects the titles of changes that would alter nothing, so
  /// the caller can say so when the service gave no words of its own.
  Future<List<Step>> plan(
    LocalAgentResult result, {
    bool fromService = false,
    TaskGroup? group,
    List<String>? unchanged,
  }) async {
    final out = <Step>[];
    await _add(out, result, fromService, group, unchanged);
    return out;
  }

  Future<void> _add(
    List<Step> out,
    LocalAgentResult r,
    bool fromService,
    TaskGroup? group,
    List<String>? unchanged,
  ) async {
    switch (r) {
      case Several(:final results):
        for (final child in results) {
          await _add(out, child, fromService, group, unchanged);
        }
      case AddTask():
        final named = r.group?.trim() ?? '';
        final known = named.isEmpty ? null : await _groupByName(named);
        out.addAll(
          _addTask(
            r,
            fromService,
            group ?? known,
            newGroupName: named.isEmpty || known != null ? null : named,
          ),
        );
      case AddHabit():
        out.add(_addHabitStep(r, fromService));
      case StartTimer():
        out.add(_startTimer(r, fromService));
      case ChangeTimer():
        out.addAll(await _changeTimers(r, fromService));
      case TimerQuestion():
        out.add(await _timerQuestion(r));
      case ListItems():
        out.addAll(await _listItems(r));
      case ChangeHabit():
        out.add(await _changeHabit(r, fromService));
      case HabitQuestion():
        out.add(await _habitQuestion(r));
      case LogHabit():
        out.add(await _logHabit(r, fromService));
      case CompleteTask():
        out.add(await _complete(r, fromService));
      case ChangeTask():
        final step = await _change(r, fromService, unchanged);
        if (step != null) out.add(step);
      case CreateGroup(:final name):
        final kept = name.trim();
        final existing = await _groupByName(kept);
        out.add(
          existing == null
              ? ActStep(CreateGroupAction(name: kept), fromService: fromService)
              : SayStep(
                  'You already have a category called "${existing.name}".',
                ),
        );
      case DeleteTask():
        final candidates = await openTasks(db, tasks, _today);
        final m = matchTask(r.words, candidates);
        if (m is NoTaskMatch) {
          final guess = await soundTask(db, r.words, candidates);
          if (guess != null) {
            out.add(AskCorrectionStep(original: r, title: guess.task.title));
            break;
          }
        }
        out.add(switch (m) {
          FoundTask(:final open) => ActStep(
            DeleteTaskAction(taskId: open.task.id, title: open.task.title),
            fromService: fromService,
          ),
          _ => _noMatch(r.words, m),
        });
      case DeleteLast():
        final rows =
            await (db.select(db.tasks)
                  ..orderBy([(t) => OrderingTerm.desc(t.createdAtUtc)])
                  ..limit(1))
                .get();
        out.add(
          rows.isEmpty
              ? const SayStep('There are no tasks to delete.')
              : ActStep(
                  DeleteLastTaskAction(
                    taskId: rows.single.id,
                    title: rows.single.title,
                  ),
                  fromService: fromService,
                ),
        );
      case UndoLast():
        out.add(const UndoLastStep());
      case NeedsTitle():
        out.add(
          AskTitleStep(
            day: dayKey(r.day),
            timeMinutes: r.time?.minutesSinceMidnight,
            groupId: group?.id,
            groupName: group?.name,
          ),
        );
      case AddMeal():
        out.add(await _meal(r, fromService));
      case AddSpending():
        out.add(await _money(r, fromService));
      case AddIncome():
        out.add(await _money(r, fromService));
      case AddWish():
        out.addAll(_addWish(r, fromService));
      case WishMoney():
        out.add(await _wishMoney(r, fromService));
      case WishQuestion():
        out.addAll(await _wishQuestion(r));
      case RememberFact():
        out.add(
          await memory.memoryOn()
              ? ActStep(
                  RememberAction(text: r.text, topic: r.topic.name),
                  fromService: fromService,
                )
              : _memoryOff,
        );
      case ForgetFact():
        if (!await memory.memoryOn()) {
          out.add(_memoryOff);
        } else {
          final fact = await memory.closestMatch(r.text);
          out.add(
            fact == null
                ? const SayStep(
                    "I don't have that in memory. You can see everything "
                    'in Settings, under Memory.',
                  )
                : ActStep(
                    ForgetAction(factId: fact.id, text: fact.content),
                    fromService: fromService,
                  ),
          );
        }
      case ListFacts():
        out.add(await _listFacts());
      case RefusedSecret():
        out.add(SayStep(r.message));
      case Question():
        if (!r.advice &&
            (r.kind == QuestionKind.today || r.kind == QuestionKind.tomorrow)) {
          out.addAll(
            await _questionDayList(r.kind == QuestionKind.today ? 0 : 1),
          );
        } else {
          out.add(SayStep(await answers.answer(r.kind)));
        }
      case SmallTalk():
        out.add(SayStep(_smallTalk(r.kind)));
      case NotUnderstood():
        out.add(SayStep(r.suggestion));
      // Kept for result types added later; every current one is handled above.
      // ignore: unreachable_switch_default
      default:
        out.add(const SayStep("I can't do that yet. $suggestionText"));
    }
  }

  Future<Step> _meal(AddMeal r, bool fromService) async {
    final unknown = [
      for (final i in r.items)
        if (!i.isKnown) i.name,
    ];
    if (unknown.isNotEmpty) {
      bool reader = false;
      final Future<bool> Function()? lookup = hasPhotoReader;
      if (lookup != null) {
        try {
          reader = await lookup();
        } catch (_) {
          reader = false;
        }
      }
      return SayStep(
        reader ? unknownFoodWithReader : unknownFoodWithoutReader,
        action: TextAction.openCamera,
      );
    }
    return ActStep(
      AddMealAction(
        mealType: r.mealType.name,
        lines: [
          for (final i in r.items)
            MealLine(
              name: i.name,
              kcal: i.kcal!.round(),
              protein: i.protein ?? 0,
              carbs: i.carbs ?? 0,
              fat: i.fat ?? 0,
              estimated: i.estimated,
            ),
        ],
      ),
      fromService: fromService,
    );
  }

  Future<Step> _money(MoneyResult r, bool fromService) async {
    final income = r is AddIncome;
    final kind = income ? 'income' : 'expense';
    final cats = (await money.categories())
        .where((c) => c.kind == kind)
        .toList();
    final cat =
        closestCategory(cats, r.category) ?? fallbackCategory(cats, kind);
    return ActStep(
      AddSpendingAction(
        income: income,
        amountMinor: r.amountMinorUnits,
        categoryId: cat?.id,
        categoryName: cat?.name ?? (income ? 'Income' : 'Spending'),
        note: r.note.trim(),
        day: dayKey(r.day),
        currency: r.currency.isEmpty ? currency : r.currency,
      ),
      fromService: fromService,
    );
  }

  static const SayStep _memoryOff = SayStep(
    'Memory is off. You can turn it on in Settings, under Memory.',
    action: TextAction.openMemory,
  );

  Future<Step> _listFacts() async {
    if (!await memory.memoryOn()) return _memoryOff;
    final facts = await memory.watchFacts().first;
    if (facts.isEmpty) {
      return const SayStep(
        "I don't know anything about you yet. Say \"remember that ...\" "
        'to tell me something.',
      );
    }
    final shown = facts.take(10).map((f) => f.content).join('; ');
    return SayStep('Here is what I know: $shown.');
  }

  String _smallTalk(SmallTalkKind kind) => switch (kind) {
    SmallTalkKind.greeting =>
      'Hi. Tell me a task, a meal, something you spent, or ask what is next.',
    SmallTalkKind.thanks => "You're welcome.",
    SmallTalkKind.capabilities =>
      'I can add tasks and habits, log food and spending, answer what is '
          'next, and remember things you tell me.',
    SmallTalkKind.farewell => 'Bye for now.',
  };
}
