/// A fake server, a phone that owns the copy, and a browser page over a
/// memory vault, for the Aurora online browser tests.
library;

import 'dart:convert';

import 'package:aurora/data/data.dart';
import 'package:aurora/online/browser/browser_vault.dart';
import 'package:aurora/online/browser/memory_browser_vault.dart';
import 'package:aurora/online/browser/online_link.dart';
import 'package:aurora/online/browser/page_online_browser.dart';
import 'package:aurora/online/browser/tab_lock.dart';
import 'package:aurora/online/core/sync.dart';
import 'package:aurora/online/online_ports.dart';
import 'package:aurora/web_app/session.dart';
import 'package:http/http.dart' as http;

import '../core/fake_server.dart';
import '../core/sync_helpers.dart';

final class RecordingClient extends http.BaseClient {
  RecordingClient(this.server);

  final FakeServer server;
  bool offline = false;
  final List<({String path, String body})> calls =
      <({String path, String body})>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (offline) throw http.ClientException('This browser is offline');
    final String body = await request.finalize().bytesToString();
    calls.add((path: request.url.path, body: body));
    final http.Request copy = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
    if (body.isNotEmpty) copy.body = body;
    return server.send(copy);
  }

  List<String> pullAfters() => <String>[
    for (final call in calls)
      if (call.path.endsWith('aurora_pull'))
        ((jsonDecode(call.body) as Map<Object?, Object?>)['p_after'])
            .toString(),
  ];
}

final class BrowserRig {
  BrowserRig(this.server, this.phone);

  final FakeServer server;
  final TestDevice phone;
  final MemoryBrowserVault vault = MemoryBrowserVault();
  final List<RecordingClient> clients = <RecordingClient>[];

  AppClock get clock => AppClock(clock: () => server.now.toUtc());

  String get email => phone.email;
  String get password => phone.password;
  String get passphrase => phone.passphrase;
}

Future<BrowserRig> makeRig({bool withTask = true}) async {
  final FakeServer server = FakeServer();
  final TestDevice phone = await newAccount(
    server,
    timing: const OnlineSyncTiming(
      changeDelay: Duration(milliseconds: 5),
      period: Duration(hours: 1),
      retryDelays: <Duration>[Duration(hours: 1)],
    ),
  );
  if (withTask) {
    await addTask(phone.db, 'task-1', 'Buy milk');
    await phone.syncNow();
  }
  return BrowserRig(server, phone);
}

PageOnlineBrowser makeBrowser(
  BrowserRig rig, {
  IncomingLink link = IncomingLink.none,
  TabLock? tabLock,
  BrowserVault? vault,
}) {
  final RecordingClient client = RecordingClient(rig.server);
  rig.clients.add(client);
  return PageOnlineBrowser(
    baseUrl: 'https://online.example.test',
    publicKey: 'public-key',
    client: client,
    vault: vault ?? rig.vault,
    openDatabase: () async => AuroraDatabase.memory(),
    clock: rig.clock,
    deviceName: 'Chrome on Windows',
    redirectUrl: 'https://aurora.test/',
    incomingLink: link,
    tabLock: tabLock,
    kdf: const FastKdf(),
    timing: const OnlineSyncTiming(
      changeDelay: Duration(milliseconds: 20),
      period: Duration(hours: 1),
      retryDelays: <Duration>[Duration(hours: 1)],
    ),
    now: () => rig.server.now.toUtc(),
    apiTimeout: const Duration(seconds: 2),
  );
}

Future<void> waitForGate(
  PageOnlineBrowser browser,
  OnlineGate gate, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  if (browser.state.gate == gate) return;
  await browser
      .watch()
      .firstWhere((OnlineBrowserState state) => state.gate == gate)
      .timeout(timeout);
}

Future<void> waitForSynced(
  PageOnlineBrowser browser, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  bool synced(OnlineBrowserState state) =>
      state.gate == OnlineGate.open &&
      state.sync.stage == OnlineStage.synced &&
      state.sync.lastSynced != null;
  if (synced(browser.state)) return;
  await browser.watch().firstWhere(synced).timeout(timeout);
}

Future<void> waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final DateTime limit = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(limit)) {
      throw StateError('Timed out waiting for $condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// First visit: sign in with the phone's login, unlock with its passphrase.
Future<PageOnlineBrowser> firstVisit(
  BrowserRig rig, {
  bool stay = false,
  TabLock? tabLock,
  BrowserVault? vault,
}) async {
  final PageOnlineBrowser browser = makeBrowser(
    rig,
    tabLock: tabLock,
    vault: vault,
  );
  await browser.start();
  await waitForGate(browser, OnlineGate.signIn);
  await browser.signIn(rig.email, rig.password);
  await waitForGate(browser, OnlineGate.passphrase);
  await browser.unlock(rig.passphrase, stay: stay);
  await waitForGate(browser, OnlineGate.open);
  await waitForSynced(browser);
  return browser;
}

Future<List<String>> taskTitles(BrowserSession session) async {
  final List<Task> rows = await session.db.select(session.db.tasks).get();
  return rows.map((Task t) => t.title).toList()..sort();
}
