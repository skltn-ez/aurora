/// Fakes and helpers for the browser app tests: an in-memory database, a
/// scripted link, a scripted session and a fake assistant.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:aurora/assistant/assistant.dart';
import 'package:aurora/data/data.dart';
import 'package:aurora/link/link_ports.dart';
import 'package:aurora/web_app/browser_app.dart';
import 'package:aurora/web_app/browser_history_stub.dart';
import 'package:aurora/web_app/session.dart';
import 'package:aurora/web_app/web_photo_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeBrowserLink implements BrowserLink {
  FakeBrowserLink([
    BrowserLinkState state = const BrowserLinkState(BrowserLinkStage.code),
  ]) : _state = state;

  BrowserLinkState _state;
  final StreamController<BrowserLinkState> _changes =
      StreamController<BrowserLinkState>.broadcast();
  final List<String> connects = <String>[];
  int retries = 0;
  int disconnects = 0;

  @override
  BrowserLinkState get state => _state;

  @override
  Stream<BrowserLinkState> watch() async* {
    yield _state;
    yield* _changes.stream;
  }

  void emit(BrowserLinkState next) {
    _state = next;
    _changes.add(next);
  }

  @override
  Future<void> connect(String code) async {
    connects.add(code);
    emit(const BrowserLinkState(BrowserLinkStage.connecting));
  }

  @override
  Future<void> retry() async {
    retries++;
  }

  @override
  Future<void> disconnect() async {
    disconnects++;
    emit(const BrowserLinkState(BrowserLinkStage.code));
  }

  Future<void> close() => _changes.close();
}

class FakeAssistant implements Assistant {
  final List<ChatEntry> entries = <ChatEntry>[];
  final StreamController<List<ChatEntry>> _chat =
      StreamController<List<ChatEntry>>.broadcast();
  final StreamController<bool> _thinking = StreamController<bool>.broadcast();
  final StreamController<List<String>> _hints =
      StreamController<List<String>>.broadcast();
  int _next = 0;
  int cancels = 0;
  int addedMeals = 0;
  int addedReceipts = 0;

  @override
  Stream<List<ChatEntry>> watchChat() async* {
    yield List<ChatEntry>.of(entries);
    yield* _chat.stream;
  }

  @override
  Stream<bool> watchThinking() async* {
    yield false;
    yield* _thinking.stream;
  }

  @override
  Stream<List<String>> watchHints() async* {
    yield const <String>[];
    yield* _hints.stream;
  }

  @override
  Future<SendOutcome> send(
    String text, {
    bool heard = false,
    String? replaces,
  }) async {
    _next++;
    entries.add(UserEntry(id: 'u$_next', text: text));
    entries.add(TextEntry(id: 't$_next', text: 'Noted.'));
    _chat.add(List<ChatEntry>.of(entries));
    return SendOutcome.answered;
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<void> confirm(String cardId) async {}

  @override
  Future<void> reject(String cardId) async {}

  @override
  Future<UndoAnswer> undo(String cardId) async => UndoAnswer.done;

  @override
  Future<void> clearChat() async {}

  @override
  Future<DeletedMessages> deleteMessages(Set<String>? ids) async =>
      const DeletedMessages(0);

  @override
  Future<void> restoreMessages(DeletedMessages deleted) async {}

  @override
  Future<PhotoReadiness> photoReadiness() async => PhotoReadiness.ready;

  @override
  Future<PhotoAnswer> readPhoto(Uint8List bytes, PhotoSubject subject) async {
    if (subject == PhotoSubject.receipt) {
      return const ReceiptFound(
        merchant: 'Corner Shop',
        amountMinor: 1250,
        day: '2026-12-24',
      );
    }
    return const FoodFound(
      name: 'Toast',
      parts: <FoodPart>[
        FoodPart(name: 'Toast', kcal: 120, proteinG: 4, carbsG: 20, fatG: 2),
      ],
    );
  }

  @override
  void cancelPhoto() {
    cancels++;
  }

  @override
  Future<AddedHandle> addMeal(FoodFound food, MealSlot slot) async {
    addedMeals++;
    return AddedHandle('m1', '1');
  }

  @override
  Future<AddedHandle> addReceipt(ReceiptFound receipt) async {
    addedReceipts++;
    return AddedHandle('r1', '1');
  }

  @override
  Future<UndoAnswer> undoAdded(AddedHandle handle) async => UndoAnswer.done;

  Future<void> close() async {
    await _chat.close();
    await _thinking.close();
    await _hints.close();
  }
}

class FakeSession implements BrowserSession {
  FakeSession({
    AppClock? clock,
    List<SessionCalendar>? calendars,
    FakeAssistant? assistant,
  }) : db = AuroraDatabase.memory(),
       clock =
           clock ?? AppClock(clock: () => DateTime.utc(2026, 12, 24, 11, 42)),
       assistant = assistant ?? FakeAssistant(),
       _calendars = calendars ?? const <SessionCalendar>[];

  @override
  final AuroraDatabase db;

  @override
  final AppClock clock;

  @override
  final FakeAssistant assistant;

  final List<SessionCalendar> _calendars;
  final StreamController<List<SessionCalendar>> _calendarChanges =
      StreamController<List<SessionCalendar>>.broadcast();
  bool closed = false;

  @override
  Stream<List<SessionCalendar>> get calendars async* {
    yield _calendars;
    yield* _calendarChanges.stream;
  }

  @override
  Future<void> close() async {
    closed = true;
  }

  Future<void> dispose() async {
    await _calendarChanges.close();
    await assistant.close();
    await db.close();
  }
}

/// A window 1280 by 800 by default, with optional text scale and brightness.
void useDesktop(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  double textScale = 1.0,
  Brightness brightness = Brightness.light,
}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> settle(WidgetTester tester) async {
  for (int i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> flush(WidgetTester tester) async {
  for (int i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await settle(tester);
  }
}

Future<void> pumpBrowser(
  WidgetTester tester, {
  required FakeBrowserLink link,
  required FakeSession session,
  List<FakeSession> later = const <FakeSession>[],
  MemoryBrowserHistory? history,
  BrowserPhotoPicker? picker,
}) async {
  final List<FakeSession> next = <FakeSession>[session, ...later];
  await tester.pumpWidget(
    BrowserApp(
      link: link,
      openSession: (BrowserLink _) =>
          next.length > 1 ? next.removeAt(0) : next.first,
      history: history,
      photoPicker: picker,
    ),
  );
  await flush(tester);
}

Future<void> openTalk(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('web-talk-button')));
  await settle(tester);
}

/// A connected app ready for shell tests.
Future<
  ({FakeBrowserLink link, FakeSession session, MemoryBrowserHistory history})
>
pumpConnected(
  WidgetTester tester, {
  String? hash,
  List<SessionCalendar>? calendars,
  Size size = const Size(1280, 800),
  double textScale = 1.0,
  Brightness brightness = Brightness.light,
  BrowserPhotoPicker? picker,
  List<FakeSession> later = const <FakeSession>[],
}) async {
  useDesktop(tester, size: size, textScale: textScale, brightness: brightness);
  final FakeBrowserLink link = FakeBrowserLink(
    const BrowserLinkState(BrowserLinkStage.connected),
  );
  final FakeSession session = FakeSession(calendars: calendars);
  final MemoryBrowserHistory history = MemoryBrowserHistory(initialHash: hash);
  await pumpBrowser(
    tester,
    link: link,
    session: session,
    later: later,
    history: history,
    picker: picker,
  );
  addTearDown(() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(session.dispose);
  });
  return (link: link, session: session, history: history);
}
