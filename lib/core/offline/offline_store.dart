import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Local storage for offline mode: a read cache (last successful Supabase
/// responses) and a write outbox (operations queued while offline, replayed
/// in order when the connection returns).
class OfflineStore {
  OfflineStore._();

  static const _cacheBoxName = 'offline_cache';
  static const _outboxBoxName = 'offline_outbox';

  static Box<String>? _cache;
  static Box<String>? _outbox;

  static bool get isReady => _cache != null && _outbox != null;

  static Future<void> init() async {
    await Hive.initFlutter();
    _cache = await Hive.openBox<String>(_cacheBoxName);
    _outbox = await Hive.openBox<String>(_outboxBoxName);
  }

  @visibleForTesting
  static Future<void> initForTest() async {
    _cache = await Hive.openBox<String>(_cacheBoxName);
    _outbox = await Hive.openBox<String>(_outboxBoxName);
  }

  // ---- Read cache ----

  static Future<void> saveRows(
      String key, List<Map<String, dynamic>> rows) async {
    await _cache?.put(key, jsonEncode(rows));
  }

  static List<Map<String, dynamic>>? readRows(String key) {
    final raw = _cache?.get(key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveMap(String key, Map<String, dynamic> map) async {
    await _cache?.put(key, jsonEncode(map));
  }

  static Map<String, dynamic>? readMap(String key) {
    final raw = _cache?.get(key);
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  // ---- Write outbox ----

  static Map<String, dynamic> insertOp(
          String table, Map<String, dynamic> payload) =>
      {'table': table, 'type': 'insert', 'payload': payload};

  static Map<String, dynamic> updateOp(String table,
          Map<String, dynamic> payload, Map<String, dynamic> match) =>
      {'table': table, 'type': 'update', 'payload': payload, 'match': match};

  static Map<String, dynamic> deleteOp(
          String table, Map<String, dynamic> match) =>
      {'table': table, 'type': 'delete', 'match': match};

  static Map<String, dynamic> upsertOp(
          String table, Object payload, String onConflict) =>
      {
        'table': table,
        'type': 'upsert',
        'payload': payload,
        'onConflict': onConflict,
      };

  static Future<void> enqueue(Map<String, dynamic> op) async {
    final stamped = {
      ...op,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
    await _outbox?.add(jsonEncode(stamped));
  }

  /// Pending operations in the order they were queued, each with its
  /// Hive key under '_key' so it can be removed after a successful sync.
  static List<Map<String, dynamic>> pendingOps() {
    final box = _outbox;
    if (box == null) return const [];
    final ops = <Map<String, dynamic>>[];
    for (final key in box.keys) {
      final raw = box.get(key);
      if (raw == null) continue;
      try {
        final op = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        op['_key'] = key;
        ops.add(op);
      } catch (_) {
        // Skip unreadable entries.
      }
    }
    return ops;
  }

  static List<Map<String, dynamic>> pendingForTable(String table) =>
      pendingOps().where((op) => op['table'] == table).toList();

  static Future<void> removeOp(Object key) async {
    await _outbox?.delete(key);
  }

  static int get pendingCount => _outbox?.length ?? 0;

  static ValueListenable<Box<String>>? get outboxListenable =>
      _outbox?.listenable();
}
