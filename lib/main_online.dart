/// Starts Aurora online in a browser: the page's own database, the locked
/// vault and the gate before the laptop shell opens.
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:drift/wasm.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/wasm.dart';
import 'package:web/web.dart' as web;

import 'data/aurora_database.dart';
import 'data/time.dart';
import 'online/browser/browser_vault.dart';
import 'online/browser/device_name.dart';
import 'online/browser/indexed_db_vault.dart';
import 'online/browser/online_link.dart';
import 'online/browser/online_link_web.dart';
import 'online/browser/page_online_browser.dart';
import 'online/browser/tab_lock.dart';
import 'online/online_config.dart';
import 'online/online_ports.dart';
import 'platform/reminders/src/time_zones.dart';
import 'web_app/online_app.dart';
import 'web_app/session.dart';

Future<void> main() async {
  setUrlStrategy(null);
  WidgetsFlutterBinding.ensureInitialized();

  // Read and remove an email link before anything else, including the router.
  final IncomingLink incoming = takeIncomingLinkFromAddress();

  if (!onlineConfigured) {
    runApp(const ProviderScope(child: OnlineApp(openSession: _noSession)));
    return;
  }

  final AppClock clock = await _browserClock();
  final BrowserVault vault = IndexedDbVault();
  final PageOnlineBrowser browser = PageOnlineBrowser(
    baseUrl: onlineUrl,
    publicKey: onlineKey,
    client: http.Client(),
    vault: vault,
    openDatabase: _openBrowserDatabase,
    clock: clock,
    deviceName: browserDeviceName(web.window.navigator.userAgent),
    redirectUrl: 'https://$onlineAddress/',
    incomingLink: incoming,
    tabLock: createTabLock(),
    now: () => clock.now().toUtc(),
  );
  _wirePageEvents(browser);
  unawaited(browser.start());

  runApp(
    ProviderScope(
      overrides: [onlineBrowserProvider.overrideWithValue(browser)],
      child: OnlineApp(
        openSession: (OnlineBrowser b) =>
            b is PageOnlineBrowser ? b.buildSession() : null,
      ),
    ),
  );
}

Future<BrowserSession?> _noSession(OnlineBrowser _) async => null;

Future<AppClock> _browserClock() async {
  try {
    return await deviceAppClock();
  } catch (_) {
    return AppClock(clock: DateTime.now);
  }
}

Future<AuroraDatabase> _openBrowserDatabase() async {
  // sqlite3.wasm sits beside the page. The database lives in memory only:
  // no worker and never on disk.
  final CommonSqlite3 sqlite3 = await WasmSqlite3.loadFromUrl(
    Uri.parse('sqlite3.wasm'),
  );
  sqlite3.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
  return AuroraDatabase(WasmDatabase.inMemory(sqlite3));
}

void _wirePageEvents(PageOnlineBrowser browser) {
  browser.setOnScreen(!web.document.hidden);
  web.document.onvisibilitychange = ((web.Event _) {
    final bool showing = !web.document.hidden;
    browser.setOnScreen(showing);
    if (showing) unawaited(browser.resume());
  }).toJS;
  web.window.onfocus = ((web.Event _) {
    unawaited(browser.resume());
  }).toJS;
  web.window.ononline = ((web.Event _) {
    unawaited(browser.networkBack());
  }).toJS;
}
