import 'package:supabase_flutter/supabase_flutter.dart';

import 'prayer_history_store.dart';

/// Reconciles one authenticated user's local rows with their RLS-protected rows.
/// For the same prayer/day, the most recently updated state wins.
class PrayerSyncService {
  PrayerSyncService._();
  static final instance = PrayerSyncService._();

  final _store = PrayerHistoryStore.instance;
  bool _running = false;
  bool _runAgain = false;

  Future<void> syncCurrentUser() async {
    if (_running) {
      // Something changed during this sync, so send it straight after.
      _runAgain = true;
      return;
    }
    User? user;
    try {
      user = Supabase.instance.client.auth.currentUser;
    } catch (_) {
      return;
    }
    if (user == null) return;
    _running = true;
    try {
      final client = Supabase.instance.client;
      final remote = await client
          .from('prayer_checkins')
          .select('local_date, prayer_key, is_completed, updated_at_utc')
          .eq('user_id', user.id);
      final localRows = await _store.syncRows(ownerId: user.id);
      final localByKey = {
        for (final row in localRows)
          '${row['local_date']}|${row['prayer_key']}': row,
      };
      final remoteByKey = {
        for (final row in remote)
          '${row['local_date']}|${row['prayer_key']}': row,
      };

      var changed = false;
      for (final entry in remoteByKey.entries) {
        final local = localByKey[entry.key];
        final server = entry.value;
        if (local == null ||
            DateTime.parse(server['updated_at_utc'] as String)
                .isAfter(DateTime.parse(local['updated_at_utc'] as String))) {
          await _store.mergeSyncedRow(
            ownerId: user.id,
            localDate: server['local_date'] as String,
            prayerKey: server['prayer_key'] as String,
            completed: server['is_completed'] as bool,
            updatedAtUtc: server['updated_at_utc'] as String,
          );
          changed = true;
        }
      }

      if (changed) _store.changes.value++;

      final merged = await _store.syncRows(ownerId: user.id);
      if (merged.isNotEmpty) {
        await client.from('prayer_checkins').upsert([
          for (final row in merged)
            {
              'user_id': user.id,
              'local_date': row['local_date'],
              'prayer_key': row['prayer_key'],
              'is_completed': (row['is_completed'] as int) == 1,
              'updated_at_utc': row['updated_at_utc'],
            },
        ], onConflict: 'user_id,local_date,prayer_key');
      }
    } finally {
      _running = false;
    }
    if (_runAgain) {
      _runAgain = false;
      await syncCurrentUser();
    }
  }
}
