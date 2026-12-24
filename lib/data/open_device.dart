/// Opens the database file on the phone, and an in-memory one for tests.
library;

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

/// Shared across isolates, so a notification button and the open app use one
/// connection and the screens see its changes.
QueryExecutor openOnDevice() => driftDatabase(
  name: 'aurora',
  native: const DriftNativeOptions(shareAcrossIsolates: true),
);

QueryExecutor openInMemory() => NativeDatabase.memory();
