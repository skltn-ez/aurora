/// Photos of food and receipts: read through the AI service, then saved only
/// when the user says so (the Photo screen's own "Add" button).
library;

import 'dart:typed_data';

import 'package:aurora/agent/local/local_agent.dart';
import 'package:aurora/agent/remote/remote_agent.dart';
import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/assistant/matching.dart';
import 'package:aurora/assistant/photo_foods.dart';
import 'package:aurora/assistant/runner.dart';
import 'package:aurora/data/data.dart' hide MealItem;

class PhotoFlow {
  PhotoFlow({
    required this.remote,
    required this.settings,
    required this.ctx,
    required this.runner,
    required this.money,
    required this.food,
  });

  final RemoteAgent remote;
  final SettingsRepository settings;
  final AppClock ctx;
  final ActionRunner runner;
  final MoneyRepository money;
  final FoodRepository food;

  AiCancelToken? _token;

  Future<PhotoReadiness> readiness() async => (await remote.order()).isEmpty
      ? PhotoReadiness.needsKey
      : PhotoReadiness.ready;

  void cancel() => _token?.cancel();

  /// Never throws: any failure becomes a [PhotoProblem].
  Future<PhotoAnswer> read(Uint8List bytes, PhotoSubject subject) async {
    final token = AiCancelToken();
    _token = token;
    try {
      final currency = await settings.getString(SettingKeys.currency) ?? 'Rs';
      final outcome = await remote.readPhoto(
        bytes,
        subject == PhotoSubject.food ? PhotoKind.food : PhotoKind.receipt,
        today: DateTime.parse(ctx.today()),
        currency: currency,
        cancel: token,
      );
      return await _answer(outcome, subject);
    } catch (_) {
      return const PhotoProblem('That photo could not be read. Try another.');
    } finally {
      if (identical(_token, token)) _token = null;
    }
  }

  Future<PhotoAnswer> _answer(
    RemoteOutcome<PhotoReading> outcome,
    PhotoSubject subject,
  ) async {
    switch (outcome) {
      case RemoteAnswered(:final value):
        return _reading(value, subject);
      case RemoteRefused():
        return const PhotoProblem('The AI service would not answer that.');
      case RemoteCancelled():
        return const PhotoCancelled();
      case RemoteUnavailable(:final reason, :final message):
        return PhotoProblem(
          message,
          action: reason == RemoteUnavailableReason.noKey
              ? TextAction.openKeys
              : null,
        );
    }
  }

  Future<PhotoAnswer> _reading(PhotoReading r, PhotoSubject subject) async {
    switch (r) {
      case PhotoFood(:final meal, :final portion):
        if (subject != PhotoSubject.food) {
          return const PhotoProblem('That looks like food, not a receipt.');
        }
        return _food(meal, portion);
      case PhotoReceipt(:final spending, :final merchant):
        if (subject != PhotoSubject.receipt) {
          return const PhotoProblem('That looks like a receipt, not food.');
        }
        return _receipt(spending, merchant);
      case PhotoUnrecognised():
        return PhotoProblem(
          subject == PhotoSubject.food
              ? "That doesn't look like food. Try another photo."
              : "That doesn't look like a receipt. Try another photo.",
        );
    }
  }

  PhotoAnswer _food(AddMeal meal, String portion) {
    if (meal.items.isEmpty) {
      return const PhotoProblem('No food was found. Try another photo.');
    }
    final foods = eachFoodOnce(meal.items);
    final unknown = [
      for (final i in foods)
        if (!i.isKnown) i.name,
    ];
    if (unknown.isNotEmpty) {
      return PhotoProblem(
        "I couldn't estimate the calories for ${unknown.join(', ')}. "
        'Type the calories instead.',
      );
    }
    return FoodFound(
      name: mealTitle([for (final i in foods) i.name]),
      parts: [
        for (var i = 0; i < foods.length; i++)
          FoodPart(
            name: foods[i].name,
            kcal: foods[i].kcal!,
            proteinG: foods[i].protein ?? 0,
            carbsG: foods[i].carbs ?? 0,
            fatG: foods[i].fat ?? 0,
            amount: i == 0 ? portion : '',
          ),
      ],
    );
  }

  Future<PhotoAnswer> _receipt(AddSpending spending, String merchant) async {
    final cats = (await money.categories())
        .where((c) => c.kind == 'expense')
        .toList();
    final cat =
        closestCategory(cats, spending.category) ??
        fallbackCategory(cats, 'expense');
    return ReceiptFound(
      merchant: merchant,
      amountMinor: spending.amountMinorUnits,
      day: dayKey(spending.day),
      categoryId: cat?.id,
    );
  }

  /// The Photo screen's "Add" for a meal.
  Future<RunResult> addMeal(FoodFound found, MealSlot slot) =>
      runner.write(() async {
        final meal = await food.createMeal(
          day: ctx.today(),
          mealType: slot.name,
          items: [
            for (final p in found.parts)
              MealItemDraft(
                name: p.name,
                kcal: p.kcal.round(),
                proteinG: p.proteinG,
                carbsG: p.carbsG,
                fatG: p.fatG,
                servings: p.servings,
              ),
          ],
          who: 'aurora',
        );
        return meal.id;
      });

  /// The Photo screen's "Add" for a receipt.
  Future<RunResult> addReceipt(ReceiptFound receipt) => runner.write(() async {
    final tx = await money.addTransaction(
      day: receipt.day,
      kind: 'expense',
      amountMinor: receipt.amountMinor,
      categoryId: receipt.categoryId,
      note: receipt.merchant,
      who: 'aurora',
    );
    return tx.id;
  });
}
