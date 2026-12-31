import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/hifz_models.dart';

class DatabaseService {
  Database? _db;
  final String? customPath;

  DatabaseService({this.customPath});

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    final dbPath = customPath ?? p.join(await getDatabasesPath(), 'murajaah_hifz.db');
    _db = await openDatabase(
      dbPath,
      version: 6,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE study_plan (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            target_days INTEGER NOT NULL,
            rest_weekday INTEGER NOT NULL,
            start_date_key TEXT NOT NULL,
            active_days_total INTEGER NOT NULL,
            selected_script TEXT NOT NULL,
            maghrib_mode TEXT NOT NULL,
            city_id TEXT NOT NULL,
            manual_maghrib_minutes INTEGER NOT NULL,
            enabled_sections TEXT NOT NULL DEFAULT 'sabaq,sabqi,manzil',
            penalties_enabled INTEGER NOT NULL DEFAULT 1,
            penalty_currency TEXT NOT NULL DEFAULT 'PKR',
            penalty_amount REAL NOT NULL DEFAULT 30.0,
            penalty_last_changed_at TEXT,
            prior_memorized_paras INTEGER NOT NULL DEFAULT 0,
            selected_paras TEXT,
            plan_direction TEXT NOT NULL DEFAULT 'first_to_last'
          )
        ''');

        await db.execute('''
          CREATE TABLE section_logs (
            date_key TEXT NOT NULL,
            section TEXT NOT NULL,
            status TEXT NOT NULL,
            completed_at TEXT,
            ayah_count INTEGER NOT NULL,
            resolved_at TEXT,
            PRIMARY KEY (date_key, section)
          )
        ''');

        await db.execute('''
          CREATE TABLE fines (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            date_key TEXT NOT NULL,
            section TEXT NOT NULL,
            amount_pkr INTEGER NOT NULL,
            amount REAL NOT NULL DEFAULT 0.0,
            currency TEXT NOT NULL DEFAULT 'PKR',
            cleared_at TEXT,
            created_at TEXT NOT NULL,
            UNIQUE (date_key, section)
          )
        ''');

        await db.execute('''
          CREATE TABLE notes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            content TEXT NOT NULL,
            category TEXT NOT NULL,
            surah_id INTEGER,
            ayah_number INTEGER,
            para_id INTEGER,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE app_prefs (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE extra_lessons (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            date_key TEXT NOT NULL,
            section TEXT NOT NULL,
            step_index INTEGER NOT NULL,
            ayah_count INTEGER NOT NULL,
            completed_at TEXT NOT NULL,
            para_id INTEGER,
            UNIQUE (date_key, section, step_index)
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          final cols = await db.rawQuery('PRAGMA table_info(section_logs)');
          final hasResolvedAt = cols.any((c) => c['name'] == 'resolved_at');
          if (!hasResolvedAt) {
            await db.execute(
              'ALTER TABLE section_logs ADD COLUMN resolved_at TEXT',
            );
          }
          await db.execute('''
            CREATE TABLE IF NOT EXISTS app_prefs (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
        }
        if (oldVersion < 3) {
          final planCols = await db.rawQuery('PRAGMA table_info(study_plan)');
          Future<void> addPlanCol(String name, String ddl) async {
            if (!planCols.any((c) => c['name'] == name)) {
              await db.execute('ALTER TABLE study_plan ADD COLUMN $ddl');
            }
          }

          await addPlanCol(
            'enabled_sections',
            "enabled_sections TEXT NOT NULL DEFAULT 'sabaq,sabqi,manzil'",
          );
          await addPlanCol(
            'penalties_enabled',
            'penalties_enabled INTEGER NOT NULL DEFAULT 1',
          );
          await addPlanCol(
            'penalty_currency',
            "penalty_currency TEXT NOT NULL DEFAULT 'PKR'",
          );
          await addPlanCol(
            'penalty_amount',
            'penalty_amount REAL NOT NULL DEFAULT 30.0',
          );
          await addPlanCol(
            'penalty_last_changed_at',
            'penalty_last_changed_at TEXT',
          );

          final fineCols = await db.rawQuery('PRAGMA table_info(fines)');
          if (!fineCols.any((c) => c['name'] == 'amount')) {
            await db.execute(
              'ALTER TABLE fines ADD COLUMN amount REAL NOT NULL DEFAULT 0.0',
            );
            await db.execute(
              'UPDATE fines SET amount = CAST(amount_pkr AS REAL)',
            );
          }
          if (!fineCols.any((c) => c['name'] == 'currency')) {
            await db.execute(
              "ALTER TABLE fines ADD COLUMN currency TEXT NOT NULL DEFAULT 'PKR'",
            );
          }
        }
        if (oldVersion < 4) {
          final planCols = await db.rawQuery('PRAGMA table_info(study_plan)');
          if (!planCols.any((c) => c['name'] == 'prior_memorized_paras')) {
            await db.execute(
              'ALTER TABLE study_plan ADD COLUMN prior_memorized_paras INTEGER NOT NULL DEFAULT 0',
            );
          }
        }
        if (oldVersion < 5) {
          final planCols = await db.rawQuery('PRAGMA table_info(study_plan)');
          if (!planCols.any((c) => c['name'] == 'selected_paras')) {
            await db.execute(
              'ALTER TABLE study_plan ADD COLUMN selected_paras TEXT',
            );
          }
          if (!planCols.any((c) => c['name'] == 'plan_direction')) {
            await db.execute(
              "ALTER TABLE study_plan ADD COLUMN plan_direction TEXT NOT NULL DEFAULT 'first_to_last'",
            );
          }
        }
        if (oldVersion < 6) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS extra_lessons (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              date_key TEXT NOT NULL,
              section TEXT NOT NULL,
              step_index INTEGER NOT NULL,
              ayah_count INTEGER NOT NULL,
              completed_at TEXT NOT NULL,
              para_id INTEGER,
              UNIQUE (date_key, section, step_index)
            )
          ''');
        }
      },
    );
    return _db!;
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }

  // --- Study Plan ---

  Future<StudyPlan?> getStudyPlan() async {
    final db = await database;
    final rows = await db.query('study_plan', where: 'id = 1', limit: 1);
    if (rows.isEmpty) return null;
    return StudyPlan.fromMap(rows.first);
  }

  Future<void> saveStudyPlan(StudyPlan plan) async {
    final db = await database;
    await db.insert(
      'study_plan',
      plan.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // --- Section Logs ---

  Future<SectionLog?> getSectionLog(String dateKey, HifzSection section) async {
    final db = await database;
    final rows = await db.query(
      'section_logs',
      where: 'date_key = ? AND section = ?',
      whereArgs: [dateKey, section.id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SectionLog.fromMap(rows.first);
  }

  Future<Map<HifzSection, SectionLog>> getLogsForDate(String dateKey) async {
    final db = await database;
    final rows = await db.query(
      'section_logs',
      where: 'date_key = ?',
      whereArgs: [dateKey],
    );
    final result = <HifzSection, SectionLog>{};
    for (final row in rows) {
      final log = SectionLog.fromMap(row);
      result[log.section] = log;
    }
    return result;
  }

  Future<List<SectionLog>> getLogsForSection(
    HifzSection section, {
    int? limit,
  }) async {
    final db = await database;
    final rows = await db.query(
      'section_logs',
      where: 'section = ?',
      whereArgs: [section.id],
      orderBy: 'date_key DESC',
      limit: limit,
    );
    return rows.map(SectionLog.fromMap).toList(growable: false);
  }

  Future<List<SectionLog>> getAllLogs() async {
    final db = await database;
    final rows = await db.query('section_logs', orderBy: 'date_key ASC');
    return rows.map(SectionLog.fromMap).toList(growable: false);
  }

  Future<void> upsertSectionLog(SectionLog log) async {
    final db = await database;
    await db.insert(
      'section_logs',
      log.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<SectionLog>> getUnresolvedMissedLogs({
    required String beforeDateKey,
    HifzSection? section,
  }) async {
    final db = await database;
    final where = section != null
        ? 'date_key < ? AND section = ? AND status = ? AND resolved_at IS NULL'
        : 'date_key < ? AND status = ? AND resolved_at IS NULL';
    final args = section != null
        ? [beforeDateKey, section.id, DayStatus.missed.id]
        : [beforeDateKey, DayStatus.missed.id];
    final rows = await db.query(
      'section_logs',
      where: where,
      whereArgs: args,
      orderBy: 'date_key ASC',
    );
    return rows.map(SectionLog.fromMap).toList(growable: false);
  }

  Future<void> markCarryOverResolved({
    required String dateKey,
    required HifzSection section,
    required String resolvedAtIso,
  }) async {
    final db = await database;
    await db.update(
      'section_logs',
      {'resolved_at': resolvedAtIso},
      where: 'date_key = ? AND section = ? AND status = ?',
      whereArgs: [dateKey, section.id, DayStatus.missed.id],
    );
  }

  Future<void> markAllCarryOversResolved({
    required HifzSection section,
    required String beforeDateKey,
    required String resolvedAtIso,
  }) async {
    final db = await database;
    await db.update(
      'section_logs',
      {'resolved_at': resolvedAtIso},
      where:
          'date_key < ? AND section = ? AND status = ? AND resolved_at IS NULL',
      whereArgs: [beforeDateKey, section.id, DayStatus.missed.id],
    );
  }

  // --- App Preferences ---

  Future<String?> getPref(String key) async {
    final db = await database;
    final rows = await db.query(
      'app_prefs',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setPref(String key, String value) async {
    final db = await database;
    await db.insert(
      'app_prefs',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, String>> getAllPrefs() async {
    final db = await database;
    final rows = await db.query('app_prefs');
    return {
      for (final r in rows) r['key'] as String: r['value'] as String,
    };
  }

  // --- Extra Lessons ---

  Future<List<ExtraLessonLog>> getAllExtraLessons() async {
    final db = await database;
    final rows = await db.query(
      'extra_lessons',
      orderBy: 'date_key ASC, step_index ASC, id ASC',
    );
    return rows.map(ExtraLessonLog.fromMap).toList(growable: false);
  }

  Future<List<ExtraLessonLog>> getExtraLessonsForDate(String dateKey) async {
    final db = await database;
    final rows = await db.query(
      'extra_lessons',
      where: 'date_key = ?',
      whereArgs: [dateKey],
      orderBy: 'step_index ASC, id ASC',
    );
    return rows.map(ExtraLessonLog.fromMap).toList(growable: false);
  }

  Future<ExtraLessonLog> insertExtraLesson(ExtraLessonLog log) async {
    final db = await database;
    final id = await db.insert(
      'extra_lessons',
      log.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return log.copyWith(id: id);
  }

  // --- Backup & Restore ---

  Future<List<FineRecord>> getAllFines() async {
    final db = await database;
    final rows = await db.query('fines', orderBy: 'date_key ASC, section ASC');
    return rows.map(FineRecord.fromMap).toList(growable: false);
  }

  Future<Map<String, dynamic>> exportAllData() async {
    final plan = await getStudyPlan();
    final logs = await getAllLogs();
    final fines = await getAllFines();
    final notes = await getNotes();
    final prefs = await getAllPrefs();
    final extras = await getAllExtraLessons();
    return {
      'studyPlan': plan?.toMap(),
      'sectionLogs': logs.map((l) => l.toMap()).toList(growable: false),
      'fines': fines.map((f) => f.toMap()).toList(growable: false),
      'notes': notes.map((n) => n.toMap()).toList(growable: false),
      'appPrefs': prefs,
      'extraLessons': extras.map((e) => e.toMap()).toList(growable: false),
    };
  }

  Future<void> restoreAllData({
    required StudyPlan? studyPlan,
    required List<SectionLog> sectionLogs,
    required List<FineRecord> fines,
    required List<HifzNote> notes,
    required Map<String, String> appPrefs,
    List<ExtraLessonLog> extraLessons = const [],
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('study_plan');
      await txn.delete('section_logs');
      await txn.delete('fines');
      await txn.delete('notes');
      await txn.delete('app_prefs');
      await txn.delete('extra_lessons');

      if (studyPlan != null) {
        await txn.insert(
          'study_plan',
          studyPlan.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final log in sectionLogs) {
        await txn.insert(
          'section_logs',
          log.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final fine in fines) {
        final map = Map<String, Object?>.from(fine.toMap())..remove('id');
        await txn.insert(
          'fines',
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final note in notes) {
        final map = Map<String, Object?>.from(note.toMap())..remove('id');
        await txn.insert('notes', map);
      }
      for (final entry in appPrefs.entries) {
        await txn.insert(
          'app_prefs',
          {'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final extra in extraLessons) {
        final map = Map<String, Object?>.from(extra.toMap())..remove('id');
        await txn.insert(
          'extra_lessons',
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  // --- Fines ---

  Future<void> insertFineIfAbsent(FineRecord fine) async {
    final db = await database;
    await db.insert(
      'fines',
      fine.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<double> getUnpaidFineAmount(HifzSection section) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0.0) AS total FROM fines WHERE section = ? AND cleared_at IS NULL',
      [section.id],
    );
    return (rows.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  Future<int> getUnpaidFineTotal(HifzSection section) async {
    final total = await getUnpaidFineAmount(section);
    return total.round();
  }

  Future<Map<HifzSection, double>> getAllUnpaidFineAmounts() async {
    final result = <HifzSection, double>{
      for (final s in HifzSection.values) s: 0.0,
    };
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT section, COALESCE(SUM(amount), 0.0) AS total FROM fines WHERE cleared_at IS NULL GROUP BY section',
    );
    for (final r in rows) {
      final sec = HifzSection.fromId(r['section'] as String);
      result[sec] = (r['total'] as num?)?.toDouble() ?? 0.0;
    }
    return result;
  }

  Future<Map<HifzSection, int>> getAllUnpaidFineTotals() async {
    final amounts = await getAllUnpaidFineAmounts();
    return {for (final e in amounts.entries) e.key: e.value.round()};
  }

  Future<List<FineRecord>> getFinesForSection(
    HifzSection section, {
    bool onlyUnpaid = false,
  }) async {
    final db = await database;
    final rows = await db.query(
      'fines',
      where: onlyUnpaid ? 'section = ? AND cleared_at IS NULL' : 'section = ?',
      whereArgs: [section.id],
      orderBy: 'date_key DESC',
    );
    return rows.map(FineRecord.fromMap).toList(growable: false);
  }

  Future<int> markFinesCleared({
    HifzSection? section,
    required String clearedAtIso,
  }) async {
    final db = await database;
    if (section != null) {
      return db.update(
        'fines',
        {'cleared_at': clearedAtIso},
        where: 'section = ? AND cleared_at IS NULL',
        whereArgs: [section.id],
      );
    }
    return db.update(
      'fines',
      {'cleared_at': clearedAtIso},
      where: 'cleared_at IS NULL',
    );
  }

  // --- Notes ---

  Future<List<HifzNote>> getNotes({
    String? query,
    NoteCategory? category,
    int? paraId,
    int? surahId,
    int? ayahNumber,
  }) async {
    final db = await database;
    final whereParts = <String>[];
    final args = <Object?>[];

    if (category != null) {
      whereParts.add('category = ?');
      args.add(category.id);
    }
    if (paraId != null) {
      whereParts.add('para_id = ?');
      args.add(paraId);
    }
    if (surahId != null) {
      whereParts.add('surah_id = ?');
      args.add(surahId);
    }
    if (ayahNumber != null) {
      whereParts.add('ayah_number = ?');
      args.add(ayahNumber);
    }
    if (query != null && query.trim().isNotEmpty) {
      final like = '%${query.trim()}%';
      whereParts.add('(title LIKE ? OR content LIKE ?)');
      args.addAll([like, like]);
    }

    final rows = await db.query(
      'notes',
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'updated_at DESC',
    );
    return rows.map(HifzNote.fromMap).toList(growable: false);
  }

  Future<HifzNote> insertNote(HifzNote note) async {
    final db = await database;
    final id = await db.insert('notes', note.toMap());
    return note.copyWith(id: id);
  }

  Future<void> updateNote(HifzNote note) async {
    if (note.id == null) {
      throw ArgumentError('Cannot update note without id');
    }
    final db = await database;
    await db.update(
      'notes',
      note.toMap(),
      where: 'id = ?',
      whereArgs: [note.id],
    );
  }

  Future<void> deleteNote(int id) async {
    final db = await database;
    await db.delete('notes', where: 'id = ?', whereArgs: [id]);
  }
}
