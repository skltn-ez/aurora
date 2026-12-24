/// Starts Aurora in a browser. The phone keeps the database and does all
/// the background work; this build is only the window onto it.
library;

import 'package:material_ui/material_ui.dart';

import 'web_app/browser_app.dart';
import 'web_app/wiring.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    BrowserApp(link: createBrowserLink(), openSession: openBrowserSession),
  );
}
