import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AuroraDatabase db;
  final ctx = AppClock(clock: () => DateTime(2026, 12, 22, 10));
  setUp(() => db = AuroraDatabase.memory());
  tearDown(() => db.close());

  test('clearing a task time is saved', () async {
    final r = TaskRepository(db, ctx);
    final t = await r.createTask(
      title: 'A',
      day: '2026-12-22',
      timeMinutes: 600,
    );
    await r.updateTask(t.copyWith(timeMinutes: const Value(null)));
    expect((await db.select(db.tasks).getSingle()).timeMinutes, isNull);
  });

  test('moving a task writes a readable sentence', () async {
    final r = TaskRepository(db, ctx);
    final t = await r.createTask(
      title: 'A',
      day: '2026-12-22',
      timeMinutes: 600,
    );
    await r.updateTask(t.copyWith(day: '2026-12-23'));
    final h = await HistoryRepository(db, ctx).watchHistory().first;
    expect(h.first.summary, 'Moved A to 2026-12-23, 10:00 am');
  });

  test('a deleted built-in category stays deleted after reopening', () async {
    final m = MoneyRepository(db, ctx, SettingsRepository(db, ctx));
    final c = (await m.categories()).firstWhere(
      (c) => c.kind == 'expense' && c.id != 'fun',
    );
    await m.deleteCategory(c.id);
    await db.ensureDefaults();
    expect(await m.categoryById(c.id), isNull);
  });

  test('deleting fun while it has spending works', () async {
    final m = MoneyRepository(db, ctx, SettingsRepository(db, ctx));
    await m.addTransaction(
      day: '2026-12-22',
      kind: 'expense',
      amountMinor: 100,
      categoryId: 'fun',
    );
    await m.deleteCategory('fun');
    expect(await m.categoryById('fun'), isNull);
  });

  test('undoing a task delete restores its bill link', () async {
    final t = await TaskRepository(
      db,
      ctx,
    ).createTask(title: 'Pay', day: '2026-12-22');
    final m = MoneyRepository(db, ctx, SettingsRepository(db, ctx));
    await m.addBill(
      title: 'Net',
      amountMinor: 100,
      dueDay: '2026-12-22',
      taskId: t.id,
    );
    await TaskRepository(db, ctx).deleteTask(t.id);
    await HistoryRepository(db, ctx).undoLatest();
    expect((await db.select(db.bills).getSingle()).taskId, t.id);
  });

  test('undoLatest twice walks back two changes', () async {
    final r = TaskRepository(db, ctx);
    await r.createTask(title: 'A', day: '2026-12-22');
    await r.createTask(title: 'B', day: '2026-12-22');
    final h = HistoryRepository(db, ctx);
    await h.undoLatest();
    await h.undoLatest();
    expect(await db.select(db.tasks).get(), isEmpty);
  });

  test('fast taps on a count habit all count', () async {
    final r = HabitRepository(db, ctx);
    final h = await r.createHabit(
      name: 'Water',
      kind: 'count',
      goal: 8,
      unit: 'glasses',
    );
    await Future.wait([
      for (var i = 0; i < 4; i++) r.adjustCount(h.id, '2026-12-22', 1),
    ]);
    expect((await r.entryOn(h.id, '2026-12-22'))!.value, 4);
  });

  test('chat order holds when messages share a time', () async {
    final r = ChatRepository(db, ctx);
    for (var i = 0; i < 20; i++) {
      await r.addMessage(who: 'me', body: '$i');
    }
    expect((await r.watchRecent().first).map((m) => m.body), [
      for (var i = 0; i < 20; i++) '$i',
    ]);
  });
}
