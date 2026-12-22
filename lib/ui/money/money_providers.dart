/// Riverpod providers for the Money page and its sheets. Screens read these;
/// they never build a repository.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_providers.dart';
import '../../data/data.dart';
import 'money_format.dart';

/// The current `yyyy-MM-dd` day. Emits right away, again at each local
/// midnight, and whenever the app returns to the foreground, so the Money
/// and Food pages follow day and month changes while the app stays open.
final dayKeyProvider = StreamProvider.autoDispose<String>((ref) {
  final AppClock clock = ref.watch(appClockProvider);
  late StreamController<String> controller;
  Timer? timer;
  AppLifecycleListener? lifecycle;
  var cancelled = false;

  void emit() {
    if (!cancelled && !controller.isClosed) controller.add(clock.today());
  }

  void scheduleMidnight() {
    final DateTime now = clock.now();
    final DateTime next = DateTime(now.year, now.month, now.day + 1);
    timer?.cancel();
    timer = Timer(next.difference(now), () {
      emit();
      scheduleMidnight();
    });
  }

  controller = StreamController<String>(
    onListen: () {
      emit();
      scheduleMidnight();
      lifecycle = AppLifecycleListener(onResume: emit);
    },
    onCancel: () {
      cancelled = true;
      timer?.cancel();
      lifecycle?.dispose();
      lifecycle = null;
      return controller.close();
    },
  );
  return controller.stream;
});

/// The currency setting, `Rs` until settings have loaded.
final currencyProvider = Provider<String>((ref) {
  final Map<String, Setting>? all = ref.watch(settingsProvider).value;
  final String? value = all?[SettingKeys.currency]?.value;
  return value == null || value.isEmpty ? 'Rs' : value;
});

/// Whether a `suggestionsMoney` switch is on. Defaults to on, as seeded.
final moneyTipsOnProvider = Provider<bool>((ref) {
  final Map<String, Setting>? all = ref.watch(settingsProvider).value;
  return (all?[SettingKeys.suggestionsMoney]?.value ?? 'true') == 'true';
});

/// This month's budget: limits, spending per category, days left. Rebuilds
/// when the day rolls over so a new month is picked up.
final monthBudgetProvider = StreamProvider.autoDispose<MonthBudget>((ref) {
  ref.watch(dayKeyProvider);
  return ref.watch(moneyRepositoryProvider).watchMonthBudget();
});

/// Transactions of the current month, newest day first.
final monthTransactionsProvider =
    StreamProvider.autoDispose<List<MoneyTransaction>>((ref) {
      final String today =
          ref.watch(dayKeyProvider).value ??
          ref.watch(appClockProvider).today();
      return ref
          .watch(moneyRepositoryProvider)
          .watchTransactionsBetween(
            '${today.substring(0, 7)}-01',
            lastDayOfMonth(today),
          );
    });

/// Bills not paid yet, soonest first.
final openBillsProvider = StreamProvider.autoDispose<List<Bill>>(
  (ref) => ref.watch(moneyRepositoryProvider).watchBills(unsettledOnly: true),
);

/// Every category, expense and income, in the order the design lists them.
final categoriesProvider = StreamProvider.autoDispose<List<Category>>(
  (ref) => ref.watch(moneyRepositoryProvider).watchCategories(),
);

/// Open money suggestions, oldest first. The page shows the first one.
final openMoneySuggestionsProvider =
    StreamProvider.autoDispose<List<Suggestion>>(
      (ref) => ref
          .watch(suggestionRepositoryProvider)
          .watchOpen()
          .map(
            (List<Suggestion> all) =>
                all.where((Suggestion s) => s.kind == 'money').toList(),
          ),
    );
