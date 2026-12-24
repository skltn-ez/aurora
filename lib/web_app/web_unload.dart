/// The browser's own "leave page" question, behind a tiny interface so tests
/// can run without a browser.
library;

import 'web_unload_stub.dart'
    if (dart.library.js_interop) 'web_unload_web.dart'
    as impl;

/// Asks the browser to confirm before leaving the page while [warn] is true.
void setUnloadWarning(bool warn) => impl.setUnloadWarning(warn);
