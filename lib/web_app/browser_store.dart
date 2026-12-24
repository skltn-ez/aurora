/// What the page keeps in this browser: only the pass that lets it back in.
library;

import 'package:aurora/link/link_client.dart';

import 'browser_store_stub.dart'
    if (dart.library.js_interop) 'browser_store_web.dart'
    as impl;

abstract interface class BrowserStore implements LinkMemory {
  /// The phone's address: where this page came from.
  Uri get origin;

  /// Loads the page again because the phone has another version. Only once in
  /// a row, so two versions that never agree cannot loop.
  void reloadOnce();
}

BrowserStore createBrowserStore() => impl.createStore();
