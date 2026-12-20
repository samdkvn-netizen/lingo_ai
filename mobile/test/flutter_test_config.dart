import 'dart:async';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Test bootstrap: registers the FFI database factory so `sqflite` works
/// on the host (Windows) for repository and widget tests.
///
/// `databaseFactoryFfiNoIsolate` runs SQLite in-process instead of on a
/// background isolate. `testWidgets` executes in a FakeAsync zone where
/// isolate replies never complete, which previously made DB-backed widget
/// tests hang.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  await testMain();
}
