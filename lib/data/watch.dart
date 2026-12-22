import 'dart:async';

import 'package:drift/drift.dart';

import 'aurora_database.dart';

/// Re-run [read] whenever any of [tables] changes. Used for queries that span
/// several tables (e.g. the merged agenda or food totals).
///
/// The update subscription is opened before the first read so no write can
/// slip between them; updates arriving mid-read are coalesced into one more
/// read, so consumers never see a stale value after a fresh one. Read errors
/// are forwarded to the stream with [StreamController.addError].
Stream<T> watchTables<T>(
  AuroraDatabase db,
  Iterable<TableInfo<Table, dynamic>> tables,
  Future<T> Function() read,
) {
  late StreamController<T> controller;
  StreamSubscription<Set<TableUpdate>>? sub;
  var reading = false;
  var pending = false;
  var cancelled = false;

  bool open() => !cancelled && !controller.isClosed;

  Future<void> emit() async {
    if (reading) {
      pending = true;
      return;
    }
    reading = true;
    try {
      do {
        pending = false;
        final T value;
        try {
          value = await read();
        } catch (e, st) {
          if (open()) controller.addError(e, st);
          return;
        }
        if (!open()) return;
        controller.add(value);
      } while (pending);
    } finally {
      reading = false;
    }
  }

  controller = StreamController<T>(
    onListen: () async {
      sub = db
          .tableUpdates(TableUpdateQuery.onAllTables(tables.toList()))
          .listen((_) => emit());
      await emit();
    },
    onCancel: () {
      cancelled = true;
      return sub?.cancel();
    },
  );
  return controller.stream;
}
