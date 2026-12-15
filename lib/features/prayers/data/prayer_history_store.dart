import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as paths;
import 'package:sqflite/sqflite.dart';

class PrayerMonthSummary {
  const PrayerMonthSummary({
    required this.completeDays,
    required this.checkedPrayers,
    required this.daysInMonth,
  });

  final int completeDays;
  final int checkedPrayers;
  final int daysInMonth;

  int get prayerTarget => daysInMonth * 5;

  double get completion => daysInMonth == 0 ? 0 : completeDays / daysInMonth;
}

/// One month of checked prayers, keyed by day of the month.
class PrayerMonthHistory {
  const PrayerMonthHistory({
    required this.month,
    required this.days,
    required this.hasEarlier,
  });

  /// Builds a month from rows of `local_date` and `prayer_key`.
  factory PrayerMonthHistory.fromRows(
    DateTime month,
    Iterable<Map<String, Object?>> rows, {
    bool hasEarlier = false,
  }) {
    final days = <int, Set<String>>{};
    for (final row in rows) {
      final day = int.parse((row['local_date']! as String).substring(8));
      days.putIfAbsent(day, () => {}).add(row['prayer_key']! as String);
    }
    return PrayerMonthHistory(
      month: DateTime(month.year, month.month),
      days: days,
      hasEarlier: hasEarlier,
    );
  }

  final DateTime month;
  final Map<int, Set<String>> days;

  /// Whether any prayer was checked before this month.
  final bool hasEarlier;

  int countFor(int day) => days[day]?.length ?? 0;

  int daysWith(String prayerKey) =>
      days.values.where((prayers) => prayers.contains(prayerKey)).length;

  PrayerMonthSummary get summary => PrayerMonthSummary(
    completeDays: days.values.where((prayers) => prayers.length == 5).length,
    checkedPrayers: days.values.fold(0, (sum, p) => sum + p.length),
    daysInMonth: DateTime(month.year, month.month + 1, 0).day,
  );
}

class PrayerTimeRecord {
  const PrayerTimeRecord({
    required this.locationKey,
    required this.localDate,
    required this.fajr,
    required this.dhuhr,
    required this.asr,
    required this.maghrib,
    required this.isha,
    required this.timeZoneId,
    required this.methodId,
    required this.school,
    required this.fetchedAtUtc,
  });

  final String locationKey;
  final String localDate;
  final String fajr;
  final String dhuhr;
  final String asr;
  final String maghrib;
  final String isha;
  final String timeZoneId;
  final int methodId;
  final int school;
  final String fetchedAtUtc;

  factory PrayerTimeRecord.fromRow(Map<String, Object?> row) {
    return PrayerTimeRecord(
      locationKey: row['location_key']! as String,
      localDate: row['local_date']! as String,
      fajr: row['fajr']! as String,
      dhuhr: row['dhuhr']! as String,
      asr: row['asr']! as String,
      maghrib: row['maghrib']! as String,
      isha: row['isha']! as String,
      timeZoneId: row['time_zone_id']! as String,
      methodId: row['method_id']! as int,
      school: row['school']! as int,
      fetchedAtUtc: row['fetched_at_utc']! as String,
    );
  }

  Map<String, Object?> toRow() => {
    'location_key': locationKey,
    'local_date': localDate,
    'fajr': fajr,
    'dhuhr': dhuhr,
    'asr': asr,
    'maghrib': maghrib,
    'isha': isha,
    'time_zone_id': timeZoneId,
    'method_id': methodId,
    'school': school,
    'fetched_at_utc': fetchedAtUtc,
  };
}

class PrayerHistoryStore {
  PrayerHistoryStore._();

  static final instance = PrayerHistoryStore._();

  /// Increases whenever saved check-ins change, so open screens can reload.
  final ValueNotifier<int> changes = ValueNotifier(0);

  static Database? _instance;
  static Future<Database>? _opening;

  Future<Database> get _database async {
    if (_instance != null) return _instance!;
    final opening = _opening ??= _openDatabase();
    try {
      final database = await opening;
      _instance = database;
      return database;
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<Database> _openDatabase() async {
    final databasePath = await getDatabasesPath();
    return openDatabase(
      paths.join(databasePath, 'tamam_prayer_history.db'),
      version: 3,
      onCreate: (database, version) async {
        await database.execute('''
          CREATE TABLE prayer_checkins (
            owner_id TEXT NOT NULL DEFAULT '',
            local_date TEXT NOT NULL,
            prayer_key TEXT NOT NULL,
            is_completed INTEGER NOT NULL DEFAULT 1,
            updated_at_utc TEXT NOT NULL,
            PRIMARY KEY (owner_id, local_date, prayer_key)
          )
        ''');
        await database.execute(
          'CREATE INDEX prayer_checkins_by_date ON prayer_checkins(owner_id, local_date)',
        );
        await _createPrayerTimeTables(database);
      },
      onUpgrade: (database, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createPrayerTimeTables(database);
        if (oldVersion < 3) {
          await database.execute(
            'ALTER TABLE prayer_checkins RENAME TO prayer_checkins_v2',
          );
          await database.execute('''CREATE TABLE prayer_checkins (
            owner_id TEXT NOT NULL DEFAULT '', local_date TEXT NOT NULL,
            prayer_key TEXT NOT NULL, is_completed INTEGER NOT NULL DEFAULT 1,
            updated_at_utc TEXT NOT NULL,
            PRIMARY KEY (owner_id, local_date, prayer_key))''');
          await database.execute(
            '''INSERT INTO prayer_checkins
            (owner_id, local_date, prayer_key, is_completed, updated_at_utc)
            SELECT '', local_date, prayer_key, 1, completed_at_utc FROM prayer_checkins_v2''',
          );
          await database.execute('DROP TABLE prayer_checkins_v2');
          await database.execute(
            'CREATE INDEX prayer_checkins_by_date ON prayer_checkins(owner_id, local_date)',
          );
        }
      },
    );
  }

  Future<void> _createPrayerTimeTables(Database database) async {
    await database.execute('''
      CREATE TABLE app_settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT NOT NULL
      )
    ''');
    await database.execute('''
      CREATE TABLE prayer_times (
        location_key TEXT NOT NULL,
        local_date TEXT NOT NULL,
        fajr TEXT NOT NULL,
        dhuhr TEXT NOT NULL,
        asr TEXT NOT NULL,
        maghrib TEXT NOT NULL,
        isha TEXT NOT NULL,
        time_zone_id TEXT NOT NULL,
        method_id INTEGER NOT NULL,
        school INTEGER NOT NULL,
        fetched_at_utc TEXT NOT NULL,
        PRIMARY KEY (location_key, local_date, method_id, school)
      )
    ''');
    await database.execute(
      'CREATE INDEX prayer_times_by_month ON prayer_times(location_key, local_date)',
    );
  }

  Future<String?> setting(String key) async {
    final database = await _database;
    final rows = await database.query(
      'app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['setting_value'] as String?;
  }

  Future<void> saveSetting(String key, String value) async {
    final database = await _database;
    await database.insert('app_settings', {
      'setting_key': key,
      'setting_value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<PrayerTimeRecord>> prayerTimesForMonth({
    required String locationKey,
    required DateTime month,
    required int methodId,
    required int school,
  }) async {
    final database = await _database;
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    final rows = await database.query(
      'prayer_times',
      where: 'location_key = ? AND local_date >= ? AND local_date < ? AND method_id = ? AND school = ?',
      whereArgs: [locationKey, dateKey(start), dateKey(end), methodId, school],
      orderBy: 'local_date',
    );
    return rows.map(PrayerTimeRecord.fromRow).toList(growable: false);
  }

  Future<void> savePrayerTimes(List<PrayerTimeRecord> records) async {
    final database = await _database;
    await database.transaction((transaction) async {
      final batch = transaction.batch();
      for (final record in records) {
        batch.insert(
          'prayer_times',
          record.toRow(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<Set<String>> completedPrayersForDay(
    DateTime date, {
    String ownerId = '',
  }) async {
    final database = await _database;
    final rows = await database.query(
      'prayer_checkins',
      columns: ['prayer_key'],
      where: 'owner_id = ? AND local_date = ? AND is_completed = 1',
      whereArgs: [ownerId, dateKey(date)],
    );
    return rows.map((row) => row['prayer_key']! as String).toSet();
  }

  Future<void> setPrayerCompleted({
    required DateTime date,
    required String prayerKey,
    required bool completed,
    String ownerId = '',
  }) async {
    final database = await _database;
    final localDate = dateKey(date);
    await database.insert('prayer_checkins', {
      'owner_id': ownerId,
      'local_date': localDate,
      'prayer_key': prayerKey,
      'is_completed': completed ? 1 : 0,
      'updated_at_utc': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    changes.value++;
  }

  Future<List<Map<String, Object?>>> syncRows({required String ownerId}) async {
    final database = await _database;
    return database.query(
      'prayer_checkins',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
    );
  }

  Future<void> claimGuestRows(String ownerId) async {
    final database = await _database;
    await database.transaction((tx) async {
      await tx.execute(
        '''INSERT OR IGNORE INTO prayer_checkins
        (owner_id, local_date, prayer_key, is_completed, updated_at_utc)
        SELECT ?, local_date, prayer_key, is_completed, updated_at_utc
        FROM prayer_checkins WHERE owner_id = ?''',
        [ownerId, ''],
      );
      await tx.delete('prayer_checkins', where: "owner_id = ''");
    });
    changes.value++;
  }

  /// Removes an account's history from this device after account deletion.
  Future<void> deleteOwnerRows(String ownerId) async {
    final database = await _database;
    await database.delete(
      'prayer_checkins',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
    );
    changes.value++;
  }

  Future<void> mergeSyncedRow({
    required String ownerId,
    required String localDate,
    required String prayerKey,
    required bool completed,
    required String updatedAtUtc,
  }) async {
    final database = await _database;
    await database.insert('prayer_checkins', {
      'owner_id': ownerId,
      'local_date': localDate,
      'prayer_key': prayerKey,
      'is_completed': completed ? 1 : 0,
      'updated_at_utc': updatedAtUtc,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<PrayerMonthSummary> summaryForMonth(
    DateTime month, {
    String ownerId = '',
  }) async {
    final database = await _database;
    final start = DateTime(month.year, month.month);
    final nextMonth = DateTime(month.year, month.month + 1);
    final rows = await database.query(
      'prayer_checkins',
      columns: ['local_date', 'COUNT(*) AS prayer_count'],
      where: 'owner_id = ? AND is_completed = 1 AND local_date >= ? AND local_date < ?',
      whereArgs: [ownerId, dateKey(start), dateKey(nextMonth)],
      groupBy: 'local_date',
    );

    var checkedPrayers = 0;
    var completeDays = 0;
    for (final row in rows) {
      final prayerCount = row['prayer_count']! as int;
      checkedPrayers += prayerCount;
      if (prayerCount == 5) completeDays++;
    }

    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    return PrayerMonthSummary(
      completeDays: completeDays,
      checkedPrayers: checkedPrayers,
      daysInMonth: daysInMonth,
    );
  }

  Future<PrayerMonthHistory> historyForMonth(
    DateTime month, {
    String ownerId = '',
  }) async {
    final database = await _database;
    final start = dateKey(DateTime(month.year, month.month));
    final end = dateKey(DateTime(month.year, month.month + 1));
    final rows = await database.query(
      'prayer_checkins',
      columns: ['local_date', 'prayer_key'],
      where: 'owner_id = ? AND is_completed = 1 AND local_date >= ? AND local_date < ?',
      whereArgs: [ownerId, start, end],
    );
    final earlier = await database.query(
      'prayer_checkins',
      columns: ['local_date'],
      where: 'owner_id = ? AND is_completed = 1 AND local_date < ?',
      whereArgs: [ownerId, start],
      limit: 1,
    );
    return PrayerMonthHistory.fromRows(
      month,
      rows,
      hasEarlier: earlier.isNotEmpty,
    );
  }

  static String dateKey(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
