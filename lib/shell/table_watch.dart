/// Calls [onChange] once the tables have been quiet for [delay]. A burst of
/// writes (one screen saving a task and its reminder) is one call.
library;

import 'dart:async';

import 'package:aurora/data/data.dart';
import 'package:drift/drift.dart';

/// Debounced change watcher over some tables.
final class TableWatch {
  TableWatch({
    required this.db,
    required this.tables,
    required this.onChange,
    this.delay = const Duration(milliseconds: 500),
  });

  final AuroraDatabase db;
  final List<TableInfo<Table, dynamic>> tables;
  final void Function() onChange;
  final Duration delay;

  StreamSubscription<Set<TableUpdate>>? _sub;
  Timer? _timer;

  bool get isRunning => _sub != null;

  /// Starts listening. Calling it again while running does nothing.
  void start() {
    if (_sub != null) return;
    _sub = db.tableUpdates(TableUpdateQuery.onAllTables(tables)).listen((
      Set<TableUpdate> _,
    ) {
      _timer?.cancel();
      _timer = Timer(delay, onChange);
    });
  }

  /// Stops listening and drops a pending call.
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    final StreamSubscription<Set<TableUpdate>>? sub = _sub;
    _sub = null;
    await sub?.cancel();
  }
}
