import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keep browser cache entries separate from the encrypted anonymous session.
class CacheStore {
  static const _prefix = 'chrisma.cache.';
  static const _store = FlutterSecureStorage();
  static Future<CacheStore> open() async => CacheStore();

  Future<void> put(String key, Object? json) async {
    try {
      await _store.write(key: '$_prefix$key', value: jsonEncode([DateTime.now().millisecondsSinceEpoch, json]));
    } catch (_) {
      // A browser quota error must not discard a successful online response.
      await _store.delete(key: '$_prefix$key');
    }
  }

  Future<({Object? value, DateTime updatedAt})?> get(String key) async {
    final raw = await _store.read(key: '$_prefix$key');
    if (raw == null) return null;
    final data = jsonDecode(raw) as List;
    return (value: data.last, updatedAt: DateTime.fromMillisecondsSinceEpoch(data.first as int));
  }

  Future<void> _remove(bool Function(String) matches) async {
    for (final key in (await _store.readAll()).keys) {
      if (key.startsWith(_prefix) && matches(key.substring(_prefix.length))) {
        await _store.delete(key: key);
      }
    }
  }

  Future<void> forgetGroup(String user, String group, {bool forgetList = true}) =>
      _remove((k) => (forgetList && k == '$user:groups') || k == '$user:board:$group' ||
          k == '$user:convs:$group' || k.startsWith('$user:round:$group:'));

  Future<void> clear() => _remove((_) => true);
}
