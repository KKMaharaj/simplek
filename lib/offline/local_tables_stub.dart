import 'local_tables.dart';

/// No SQLite here (the web app): an in-memory copy.
Future<LocalTables> openLocalTables(String account) async => MemoryTables();
