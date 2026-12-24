/// Starts Aurora in a browser. The phone keeps the database and does all
/// the background work; this build is only the window onto it.
library;

import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';

import 'web_app/browser_app.dart';
import 'web_app/wiring.dart';

void main() {
  // The shell keeps the address itself (browser_history.dart). Flutter would
  // write over it, and a reload would then always open Today.
  setUrlStrategy(null);
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    BrowserApp(link: createBrowserLink(), openSession: openBrowserSession),
  );
}
