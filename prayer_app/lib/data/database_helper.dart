import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'prayer_history.dart';
import 'prayer_values.dart';
import 'prayer_calculation_settings.dart';

/// Local persistence only: providers and background handlers consume this class.
///
/// SQLite timestamps are INTEGER UTC epoch milliseconds (decode with
/// DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)). Dates are separate
/// YYYY-MM-DD prayer-calendar dates; do not derive them from the UTC timestamp.
/// SQLite booleans are INTEGER 0/1. This class never schedules Android alarms or
/// performs network requests. Callers reschedule the OS alarm after a successful
/// schedule change, and must not issue operations during [close].
class DatabaseHelper {
  DatabaseHelper({this._factory, this.path});

  static final DatabaseHelper instance = DatabaseHelper();
  static const databaseName = 'prayer_app.db';
  static const schemaVersion = 6;
  static const scheduleTable = 'prayer_schedule';
  static const instancesTable = 'prayer_instances';

  final DatabaseFactory? _factory;

  /// Optional explicit file path; null uses Android's application database path.
  final String? path;
  Future<Database>? _opening;

  /// Infrastructure access; screens should use the provider, never raw SQL.
  /// Concurrent callers share one opening operation per helper/isolate.
  Future<Database> get database => _opening ??= _open();

  Future<Database> _open() async {
    try {
      final factory = _factory ?? databaseFactory;
      final resolvedPath =
          path ?? p.join(await factory.getDatabasesPath(), databaseName);
      return await factory.openDatabase(
        resolvedPath,
        options: OpenDatabaseOptions(
          version: schemaVersion,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, version) => _migrate(db, 0, version),
          onUpgrade: _migrate,
        ),
      );
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  // sqflite wraps schema callbacks in a transaction. Future versions add ordered
  // migration steps here. A table holding user history is only ever rebuilt by
  // copying every row into its replacement inside that transaction.
  static Future<void> _migrate(Database db, int from, int to) async {
    if (from < 1 && to >= 1) {
      await _createVersionOne(db);
    }
    if (from < 2 && to >= 2) {
      await db.execute('''
        CREATE TABLE prayer_calculation_settings (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          latitude REAL NOT NULL CHECK (latitude BETWEEN -90 AND 90),
          longitude REAL NOT NULL CHECK (longitude BETWEEN -180 AND 180),
          time_zone TEXT NOT NULL,
          calculation_method TEXT NOT NULL CHECK (calculation_method IN (${_sqlValues(PrayerCalculationMethod.values.map((m) => m.name))})),
          madhab TEXT NOT NULL CHECK (madhab IN (${_sqlValues(PrayerMadhab.values.map((m) => m.name))}))
        )
      ''');
    }
    if (from < 3 && to >= 3) {
      await db.execute(
        'ALTER TABLE prayer_instances ADD COLUMN history_user_id TEXT',
      );
      await db.execute(
        'ALTER TABLE prayer_instances ADD COLUMN follow_up_at INTEGER',
      );
      await db.execute('''CREATE TABLE prayer_test_records (
        date TEXT NOT NULL, prayer_name TEXT NOT NULL,
        response_bucket TEXT NOT NULL, confirmed_at INTEGER,
        PRIMARY KEY (date, prayer_name)
      )''');
    }
    if (from < 4 && to >= 4) {
      await db.execute(
        'ALTER TABLE prayer_schedule ADD COLUMN sunrise_time INTEGER',
      );
    }
    if (from < 5 && to >= 5) {
      await db.execute(
        'ALTER TABLE prayer_instances ADD COLUMN delay_count INTEGER NOT NULL DEFAULT 0 CHECK (delay_count >= 0)',
      );
      await db.execute('''UPDATE prayer_instances SET delay_count = CASE
        WHEN status='pending' AND fire_count>0 THEN fire_count
        ELSE MAX(fire_count-1, 0) END, follow_up_at=NULL''');
    }
    if (from < 6 && to >= 6) {
      // SQLite cannot change a CHECK in place. The outcome list gains
      // alarm_off and self_reported, so copy the rows into a rebuilt table.
      await _createInstancesTable(db, 'prayer_instances_v6');
      // Copy every column both tables share, so nothing saved is dropped.
      Future<Set<String>> names(String table) async => {
        for (final row in await db.rawQuery('PRAGMA table_info($table)'))
          row['name'] as String,
      };
      final shared = (await names(instancesTable))
          .intersection(await names('prayer_instances_v6'));
      final columns = shared.join(', ');
      await db.execute(
        'INSERT INTO prayer_instances_v6 ($columns) '
        'SELECT $columns FROM $instancesTable',
      );
      await db.execute('DROP TABLE $instancesTable');
      await db.execute(
        'ALTER TABLE prayer_instances_v6 RENAME TO $instancesTable',
      );
      await db.execute(
        'CREATE INDEX idx_instances_alarm ON $instancesTable (status, next_alarm_at)',
      );
    }
  }

  /// The current prayer_instances shape, with CHECKs from the shared enums.
  static Future<void> _createInstancesTable(Database db, String name) async {
    final prayers = _sqlValues(PrayerName.values.map((p) => p.storedValue));
    final statuses = _sqlValues(PrayerStatus.values.map((s) => s.name));
    final buckets = _sqlValues(ResponseBucket.values.map((b) => b.storedValue));
    await db.execute('''
      CREATE TABLE $name (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        schedule_id INTEGER NOT NULL,
        date TEXT NOT NULL CHECK ($_validDate),
        prayer_name TEXT NOT NULL CHECK (prayer_name IN ($prayers)),
        effective_time INTEGER NOT NULL CHECK (typeof(effective_time) = 'integer'),
        next_alarm_at INTEGER CHECK (next_alarm_at IS NULL OR typeof(next_alarm_at) = 'integer'),
        history_upload_failed INTEGER NOT NULL DEFAULT 0 CHECK (history_upload_failed IN (0, 1)),
        status TEXT NOT NULL DEFAULT '${PrayerStatus.pending.name}' CHECK (status IN ($statuses)),
        fire_count INTEGER NOT NULL DEFAULT 0 CHECK (typeof(fire_count) = 'integer' AND fire_count >= 0),
        first_fired_at INTEGER CHECK (first_fired_at IS NULL OR typeof(first_fired_at) = 'integer'),
        confirmed_at INTEGER CHECK (confirmed_at IS NULL OR typeof(confirmed_at) = 'integer'),
        response_bucket TEXT CHECK (response_bucket IS NULL OR response_bucket IN ($buckets)),
        history_user_id TEXT,
        follow_up_at INTEGER,
        delay_count INTEGER NOT NULL DEFAULT 0 CHECK (delay_count >= 0),
        UNIQUE (date, prayer_name),
        FOREIGN KEY (schedule_id, date, prayer_name)
          REFERENCES $scheduleTable (id, date, prayer_name) ON DELETE RESTRICT
      )
    ''');
  }

  Future<PrayerCalculationSettings?> getCalculationSettings() async {
    final rows = await (await database).query('prayer_calculation_settings');
    if (rows.isEmpty) return null;
    final row = rows.single;
    return PrayerCalculationSettings(
      latitude: (row['latitude'] as num).toDouble(),
      longitude: (row['longitude'] as num).toDouble(),
      timeZone: row['time_zone'] as String,
      method: PrayerCalculationMethod.values.byName(
        row['calculation_method'] as String,
      ),
      madhab: PrayerMadhab.values.byName(row['madhab'] as String),
    );
  }

  Future<void> saveCalculationSettings(
    PrayerCalculationSettings settings,
  ) async => _saveCalculationSettings(await database, settings);

  static Future<void> _saveCalculationSettings(
    DatabaseExecutor db,
    PrayerCalculationSettings settings,
  ) async {
    await db.insert('prayer_calculation_settings', {
      'id': 1,
      'latitude': settings.latitude,
      'longitude': settings.longitude,
      'time_zone': settings.timeZone,
      'calculation_method': settings.method.name,
      'madhab': settings.madhab.name,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static const _validDate = '''length(date) = 10
      AND date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
      AND substr(date, 1, 4) BETWEEN '0001' AND '9999'
      AND date(date, '+0 days') IS date''';

  static Future<void> _createVersionOne(Database db) async {
    final prayers = _sqlValues(PrayerName.values.map((p) => p.storedValue));
    final statuses = _sqlValues(PrayerStatus.values.map((s) => s.name));
    final buckets = _sqlValues(ResponseBucket.values.map((b) => b.storedValue));

    await db.execute('''
      CREATE TABLE $scheduleTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL CHECK ($_validDate),
        prayer_name TEXT NOT NULL CHECK (prayer_name IN ($prayers)),
        calculated_time INTEGER NOT NULL CHECK (typeof(calculated_time) = 'integer'),
        override_time INTEGER CHECK (override_time IS NULL OR typeof(override_time) = 'integer'),
        effective_time INTEGER NOT NULL CHECK (
          typeof(effective_time) = 'integer'
          AND effective_time = COALESCE(override_time, calculated_time)
        ),
        UNIQUE (date, prayer_name),
        UNIQUE (id, date, prayer_name)
      )
    ''');
    await db.execute('''
      CREATE TABLE $instancesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        schedule_id INTEGER NOT NULL,
        date TEXT NOT NULL CHECK ($_validDate),
        prayer_name TEXT NOT NULL CHECK (prayer_name IN ($prayers)),
        effective_time INTEGER NOT NULL CHECK (typeof(effective_time) = 'integer'),
        next_alarm_at INTEGER CHECK (next_alarm_at IS NULL OR typeof(next_alarm_at) = 'integer'),
        history_upload_failed INTEGER NOT NULL DEFAULT 0 CHECK (history_upload_failed IN (0, 1)),
        status TEXT NOT NULL DEFAULT '${PrayerStatus.pending.name}' CHECK (status IN ($statuses)),
        fire_count INTEGER NOT NULL DEFAULT 0 CHECK (typeof(fire_count) = 'integer' AND fire_count >= 0),
        first_fired_at INTEGER CHECK (first_fired_at IS NULL OR typeof(first_fired_at) = 'integer'),
        confirmed_at INTEGER CHECK (confirmed_at IS NULL OR typeof(confirmed_at) = 'integer'),
        response_bucket TEXT CHECK (response_bucket IS NULL OR response_bucket IN ($buckets)),
        UNIQUE (date, prayer_name),
        FOREIGN KEY (schedule_id, date, prayer_name)
          REFERENCES $scheduleTable (id, date, prayer_name) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_instances_alarm ON $instancesTable (status, next_alarm_at)
    ''');
  }

  /// Routine refreshes preserve custom times and already-processed prayers.
  /// An explicit calculation change replaces timetable times and overrides,
  /// while already-fired alarm instances keep their timing and outcome.
  Future<int> upsertPrayerSchedule({
    required String date,
    required PrayerName prayer,
    required DateTime calculatedTime,
    bool forceRecalculation = false,
  }) async {
    _validateDate(date);
    final calculated = _timestamp(calculatedTime);
    final db = await database;
    return db.transaction(
      (txn) => _upsertSchedule(
        txn,
        date,
        prayer,
        calculated,
        forceRecalculation: forceRecalculation,
      ),
    );
  }

  static Future<int> _upsertSchedule(
    DatabaseExecutor txn,
    String date,
    PrayerName prayer,
    int calculated, {
    bool forceRecalculation = false,
  }) async {
    final schedule = await _find(txn, scheduleTable, date, prayer);
    final instance = await _find(txn, instancesTable, date, prayer);
    if (schedule != null && !forceRecalculation && !_canReschedule(instance)) {
      return schedule['id'] as int;
    }
    final override = forceRecalculation
        ? null
        : schedule?['override_time'] as int?;
    final effective = override ?? calculated;
    final values = <String, Object?>{
      'date': date,
      'prayer_name': prayer.storedValue,
      'calculated_time': calculated,
      'override_time': override,
      'effective_time': effective,
    };
    if (schedule == null) {
      return txn.insert(scheduleTable, values);
    }
    final id = schedule['id'] as int;
    await txn.update(scheduleTable, values, where: 'id = ?', whereArgs: [id]);
    await _updateInstanceTime(txn, instance, effective);
    return id;
  }

  /// Saves complete days and their instances atomically, retaining existing state.
  Future<void> saveCalculatedSchedules(
    Map<String, Map<PrayerName, DateTime>> days, {
    PrayerCalculationSettings? settings,
    Map<String, DateTime> sunrises = const {},
    bool forceRecalculation = false,
  }) async {
    for (final day in days.entries) {
      _validateDate(day.key);
      if (day.value.length != PrayerName.values.length ||
          !PrayerName.values.every(day.value.containsKey)) {
        throw ArgumentError('A schedule must contain all five prayers.');
      }
      day.value.values.forEach(_timestamp);
    }
    await (await database).transaction((txn) async {
      if (settings != null) await _saveCalculationSettings(txn, settings);
      for (final day in days.entries) {
        for (final prayer in day.value.entries) {
          await _upsertSchedule(
            txn,
            day.key,
            prayer.key,
            _timestamp(prayer.value),
            forceRecalculation: forceRecalculation,
          );
        }
        await _createInstances(txn, day.key);
        final sunrise = sunrises[day.key];
        if (sunrise != null) {
          await txn.update(
            scheduleTable,
            {'sunrise_time': _timestamp(sunrise)},
            where: 'date = ? AND prayer_name = ?',
            whereArgs: [day.key, PrayerName.fajr.storedValue],
          );
        }
      }
    });
  }

  /// Creates only missing instances; repeated app-open calls preserve all state.
  Future<void> createPrayerInstances(String date) async {
    _validateDate(date);
    final db = await database;
    await db.transaction((txn) => _createInstances(txn, date));
  }

  static Future<void> _createInstances(
    DatabaseExecutor txn,
    String date,
  ) async {
    await txn.rawInsert(
      '''
        INSERT INTO $instancesTable
          (schedule_id, date, prayer_name, effective_time, next_alarm_at)
        SELECT s.id, s.date, s.prayer_name, s.effective_time, s.effective_time
        FROM $scheduleTable s
        WHERE s.date = ? AND NOT EXISTS (
          SELECT 1 FROM $instancesTable i
          WHERE i.date = s.date AND i.prayer_name = s.prayer_name
        )
      ''',
      [date],
    );
  }

  /// Null removes an override. False means missing schedule or already fired.
  /// A delayed prayer is pending too, so checking status alone would lose delays.
  Future<bool> setOverride(
    String date,
    PrayerName prayer,
    DateTime? time,
  ) async {
    _validateDate(date);
    final override = time == null ? null : _timestamp(time);
    final db = await database;
    return db.transaction((txn) async {
      final schedule = await _find(txn, scheduleTable, date, prayer);
      final instance = await _find(txn, instancesTable, date, prayer);
      if (schedule == null || !_canReschedule(instance)) return false;
      final effective = override ?? schedule['calculated_time'] as int;
      await txn.update(
        scheduleTable,
        {'override_time': override, 'effective_time': effective},
        where: 'id = ?',
        whereArgs: [schedule['id']],
      );
      await _updateInstanceTime(txn, instance, effective);
      return true;
    });
  }

  /// Records the user's answer for a prayer that passed with its alarm off.
  /// The caller has already saved it online, so nothing is queued to upload.
  /// False means this phone holds no unanswered row for that prayer.
  Future<bool> answerAlarmOff(
    String date,
    PrayerName prayer, {
    required bool prayed,
  }) async {
    _validateDate(date);
    final bucket = prayed ? ResponseBucket.selfReported : ResponseBucket.red;
    final changed = await (await database).update(
      instancesTable,
      {
        'status': (prayed ? PrayerStatus.confirmed : PrayerStatus.missed).name,
        'response_bucket': bucket.storedValue,
        'confirmed_at': null,
        'history_upload_failed': 0,
      },
      where: 'date = ? AND prayer_name = ? AND response_bucket = ?',
      whereArgs: [
        date,
        prayer.storedValue,
        ResponseBucket.alarmOff.storedValue,
      ],
    );
    return changed > 0;
  }

  /// Copies outcomes the account already saved online onto this phone's rows.
  ///
  /// After a reinstall the rows start empty, so a prayer recorded before it
  /// would show as unanswered and later expire as missed. A saved outcome
  /// replaces a row still waiting on its alarm and an automatic miss of this
  /// account's that has not uploaded yet. It never touches this account's own
  /// confirmation, a ringing alarm, or another account's answered row.
  /// Returns how many rows changed.
  Future<int> applySavedOutcomes(
    String user,
    List<PrayerHistoryRecord> records,
  ) async {
    final db = await database;
    return db.transaction((txn) async {
      var changed = 0;
      for (final record in records) {
        final answered =
            record.bucket.hasConfirmationTime ||
            record.bucket == ResponseBucket.selfReported;
        changed += await txn.update(
          instancesTable,
          {
            'status':
                (answered ? PrayerStatus.confirmed : PrayerStatus.missed).name,
            'response_bucket': record.bucket.storedValue,
            'confirmed_at': null,
            'history_user_id': user,
            'history_upload_failed': 0,
            'next_alarm_at': null,
            'follow_up_at': null,
          },
          where: '''
            date = ? AND prayer_name = ? AND status != ?
            AND NOT (status = ? AND history_user_id IS ?)
            AND (history_user_id IS NULL OR history_user_id = ?
              OR (status = ? AND fire_count = 0))
          ''',
          whereArgs: [
            historyDateKey(record.date),
            record.prayer.storedValue,
            PrayerStatus.firing.name,
            PrayerStatus.confirmed.name,
            user,
            user,
            PrayerStatus.pending.name,
          ],
        );
      }
      return changed;
    });
  }

  Future<List<Map<String, Object?>>> getPrayerSchedule(String date) =>
      _readDate(scheduleTable, date);

  Future<List<Map<String, Object?>>> getPrayerInstances(String date) =>
      _readDate(instancesTable, date);

  Future<Set<String>> completeScheduleDates(List<String> dates) async {
    if (dates.isEmpty) return {};
    dates.forEach(_validateDate);
    final placeholders = List.filled(dates.length, '?').join(',');
    final rows = await (await database).rawQuery(
      '''
      SELECT s.date FROM $scheduleTable s
      LEFT JOIN $instancesTable i ON i.schedule_id = s.id
      WHERE s.date IN ($placeholders)
      GROUP BY s.date
      HAVING COUNT(DISTINCT s.prayer_name) = ? AND COUNT(i.id) = ?
        AND MAX(CASE WHEN s.prayer_name = ? THEN s.sunrise_time END) IS NOT NULL
    ''',
      [
        ...dates,
        PrayerName.values.length,
        PrayerName.values.length,
        PrayerName.fajr.storedValue,
      ],
    );
    return rows.map((row) => row['date'] as String).toSet();
  }

  Future<List<Map<String, Object?>>> _readDate(
    String table,
    String date,
  ) async {
    _validateDate(date);
    final db = await database;
    final order = PrayerName.values
        .map((p) => "WHEN '${p.storedValue}' THEN ${p.index}")
        .join(' ');
    return db.query(
      table,
      where: 'date = ?',
      whereArgs: [date],
      orderBy: 'CASE prayer_name $order END',
    );
  }

  static Future<Map<String, Object?>?> _find(
    DatabaseExecutor db,
    String table,
    String date,
    PrayerName prayer,
  ) async {
    final rows = await db.query(
      table,
      where: 'date = ? AND prayer_name = ?',
      whereArgs: [date, prayer.storedValue],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single;
  }

  static bool _canReschedule(Map<String, Object?>? instance) =>
      instance == null ||
      (instance['status'] == PrayerStatus.pending.name &&
          instance['fire_count'] == 0);

  static Future<void> _updateInstanceTime(
    DatabaseExecutor txn,
    Map<String, Object?>? instance,
    int time,
  ) async {
    if (instance == null) return;
    await txn.update(
      instancesTable,
      {'effective_time': time, 'next_alarm_at': time},
      where: 'id = ? AND status = ? AND fire_count = 0',
      whereArgs: [instance['id'], PrayerStatus.pending.name],
    );
  }

  static void _validateDate(String value) {
    final parsed = DateTime.tryParse(value);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ||
        parsed == null ||
        parsed.year < 1 ||
        parsed.toIso8601String().substring(0, 10) != value) {
      throw ArgumentError.value(
        value,
        'date',
        'Expected a valid YYYY-MM-DD date',
      );
    }
  }

  static int _timestamp(DateTime value) {
    if (value.year < 1 || value.year > 9999) {
      throw ArgumentError.value(
        value,
        'time',
        'Year must be between 1 and 9999',
      );
    }
    return value.millisecondsSinceEpoch;
  }

  // Values come exclusively from the shared enums, never from user input.
  static String _sqlValues(Iterable<String> values) =>
      values.map((value) => "'${value.replaceAll("'", "''")}'").join(', ');

  Future<void> close() async {
    final opening = _opening;
    if (opening == null) return;
    try {
      await (await opening).close();
    } finally {
      _opening = null;
    }
  }
}
