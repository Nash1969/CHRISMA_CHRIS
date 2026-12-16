import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Offline cache (SQLite through Drift). Holds only server responses this user was already allowed to read,
/// keyed by user, so a shared phone never shows one account's game to another. Cleared on sign-out.
class CacheDb extends GeneratedDatabase {
  CacheDb(super.executor);

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  Iterable<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => customStatement(
            'create table if not exists cache (key text primary key, value text not null, updated_at integer not null)'),
      );
}

class CacheStore {
  CacheStore._(this._db);
  final CacheDb _db;

  static Future<CacheStore> open() async {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'chrisma_cache.sqlite'));
    return CacheStore._(CacheDb(NativeDatabase.createInBackground(file)));
  }

  /// In-memory store for tests.
  factory CacheStore.memory() => CacheStore._(CacheDb(NativeDatabase.memory()));

  Future<void> put(String key, Object? json) => _db.customStatement(
      'insert or replace into cache (key, value, updated_at) values (?, ?, ?)',
      [key, jsonEncode(json), DateTime.now().millisecondsSinceEpoch]);

  Future<({Object? value, DateTime updatedAt})?> get(String key) async {
    final row = await _db
        .customSelect('select value, updated_at from cache where key = ?', variables: [Variable.withString(key)])
        .getSingleOrNull();
    if (row == null) return null;
    return (
      value: jsonDecode(row.read<String>('value')),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('updated_at')),
    );
  }

  Future<void> forgetGroup(String user, String group, {bool forgetList = true}) => _db.customStatement(
      'delete from cache where key in (?, ?, ?) or instr(key, ?) = 1',
      [forgetList ? '$user:groups' : null, '$user:board:$group', '$user:convs:$group', '$user:round:$group:']);

  Future<void> clear() => _db.customStatement('delete from cache');
}
