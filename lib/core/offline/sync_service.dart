import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../network/supabase_client.dart';
import 'connectivity_service.dart';
import 'offline_store.dart';

/// Replays the offline outbox against Supabase, in order, whenever the
/// connection is available. Stops at the first failure so ordering is
/// preserved; the remaining operations retry on the next sync.
class SyncService {
  SyncService._();

  static bool _syncing = false;
  static StreamSubscription<bool>? _subscription;

  static void start() {
    _subscription ??= ConnectivityService.onlineStream.listen((online) {
      if (online) syncPending();
    });
    syncPending();
  }

  static Future<void> syncPending() async {
    if (_syncing || !OfflineStore.isReady) return;
    if (!await ConnectivityService.isOnline()) return;

    _syncing = true;
    try {
      for (final op in OfflineStore.pendingOps()) {
        try {
          await _execute(op);
          await OfflineStore.removeOp(op['_key'] as Object);
        } catch (e) {
          debugPrint('Offline sync stopped at ${op['table']}: $e');
          break;
        }
      }
    } finally {
      _syncing = false;
    }
  }

  static Future<void> _execute(Map<String, dynamic> op) async {
    final client = SupabaseConfig.client;
    final table = op['table'] as String;
    final payload = op['payload'];
    final match = (op['match'] as Map?)?.cast<String, dynamic>() ?? const {};

    switch (op['type']) {
      case 'insert':
        await client.from(table).insert(payload as Map<String, dynamic>);
      case 'update':
        var query = client
            .from(table)
            .update(payload as Map<String, dynamic>);
        for (final entry in match.entries) {
          query = query.eq(entry.key, entry.value as Object);
        }
        await query;
      case 'delete':
        var query = client.from(table).delete();
        for (final entry in match.entries) {
          query = query.eq(entry.key, entry.value as Object);
        }
        await query;
      case 'upsert':
        await client.from(table).upsert(
              payload as Object,
              onConflict: op['onConflict'] as String?,
            );
      default:
        throw Exception('Unknown offline operation: ${op['type']}');
    }
  }

  /// True when [error] looks like a network failure (as opposed to a
  /// server-side Postgrest error, which should be shown to the user).
  static bool isNetworkError(Object error) => error is! PostgrestException;
}
