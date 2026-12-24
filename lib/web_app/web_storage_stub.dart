import 'web_storage.dart';

WebSimplePrefs createSimplePrefs() => MemorySimplePrefs();

/// In-memory preferences for tests and non-web builds.
class MemorySimplePrefs implements WebSimplePrefs {
  bool _hidden = false;

  @override
  bool get simpleHidden => _hidden;

  @override
  void hideSimple() => _hidden = true;
}
