/// A browser keeps no copy of the data: it uses the phone's database through
/// the live link, so nothing can be opened here.
library;

import 'package:drift/drift.dart';

QueryExecutor openOnDevice() =>
    throw UnsupportedError('A browser has no database of its own');

QueryExecutor openInMemory() => openOnDevice();
