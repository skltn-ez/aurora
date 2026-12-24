import 'browser_store.dart';

BrowserStore createStore() => _MemoryStore();

final class _MemoryStore implements BrowserStore {
  String? _token;

  @override
  Uri get origin => Uri.parse('http://127.0.0.1');

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeToken(String token) async => _token = token;

  @override
  Future<void> clearToken() async => _token = null;

  @override
  void reloadOnce() {}
}
