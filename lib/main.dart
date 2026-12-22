import 'package:material_ui/material_ui.dart';

import 'shell/boot.dart';

/// Starts Aurora. The first frame is a blank themed screen; the database,
/// the clock and every port are set up behind it, then the app appears.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AuroraBoot());
}
