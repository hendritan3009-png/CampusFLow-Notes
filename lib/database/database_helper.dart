import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/course_model.dart';
import '../models/task_model.dart';

class DatabaseHelper {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();

  static const databaseName = 'campusflow_notes.db';
  static const localDatabaseName = 'campusflow_notes_local.db';
  static const databaseVersion = 3;
  static const tasksTable = 'tasks';
  static const coursesTable = 'courses';
  static const _accountDatabasePrefix = 'campusflow_notes_account_';

  static const defaultCourseNames = [
    'Pemrograman Mobile',
    'Basis Data',
    'Sistem Operasi',
    'Matematika Diskrit',
    'Jaringan Komputer',
    'Bahasa Inggris Akademik',
  ];

  Database? _database;
  String? _activeAccountKey;
  String? _openedAccountKey;

  String? get activeAccountKey => _activeAccountKey;

  Future<void> setActiveAccountKey(String? accountKey) async {
    final normalizedAccountKey = _normalizeAccountKey(accountKey);
    if (_activeAccountKey == normalizedAccountKey) {
      return;
    }

    await close();
    _activeAccountKey = normalizedAccountKey;
  }

  Future<Database> get database async {
    final current = _database;
    final targetAccountKey = _activeAccountKey;
    if (current != null && _openedAccountKey == targetAccountKey) {
      return current;
    }

    if (current != null) {
      await close();
    }

    final path = join(
      await getDatabasesPath(),
      _databaseNameFor(targetAccountKey),
    );
    final db = await openDatabase(
      path,
      version: databaseVersion,
      onCreate: (db, version) async {
        await _createTaskTable(db);
        await _createCourseTable(db);
        await _seedDefaultCourses(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await _createTaskTable(db);
        await _createCourseTable(db);
        await _ensureTaskColumns(db);
        await _ensureCourseColumns(db);
        await _seedCoursesFromTasks(db);
        if (oldVersion < 3) {
          await _seedDefaultCourses(db);
        }
      },
      onOpen: (db) async {
        await _createTaskTable(db);
        await _createCourseTable(db);
        await _ensureTaskColumns(db);
        await _ensureCourseColumns(db);
      },
    );

    _database = db;
    _openedAccountKey = targetAccountKey;
    return db;
  }

  Future<List<TaskModel>> getTasks() async {
    final db = await database;
    final maps = await db.query(tasksTable);
    final countRows = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM $tasksTable',
    );
    final totalRows = Sqflite.firstIntValue(countRows) ?? maps.length;
    debugPrint(
      'BackupAudit SQLite getTasks: SELECT * FROM $tasksTable '
      'returned=${maps.length}, count(*)=$totalRows, '
      'database=${_databaseNameFor(_openedAccountKey)}.',
    );
    return maps.map(TaskModel.fromMap).toList();
  }

  Future<TaskModel> insertTask(TaskModel task) async {
    final db = await database;
    final id = await db.insert(tasksTable, _mapForInsert(task.toMap()));
    return task.copyWith(id: id);
  }

  Future<void> updateTask(TaskModel task) async {
    final id = task.id;
    if (id == null) {
      throw ArgumentError('Task id is required for update.');
    }

    final db = await database;
    await db.update(tasksTable, task.toMap(), where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteTask(int id) async {
    final db = await database;
    await db.delete(tasksTable, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<CourseModel>> getCourses() async {
    final db = await database;
    final maps = await db.query(
      coursesTable,
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return maps.map(CourseModel.fromMap).toList();
  }

  Future<CourseModel> insertCourse(CourseModel course) async {
    final db = await database;
    final id = await db.insert(
      coursesTable,
      _mapForInsert(course.toMap()),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    return course.copyWith(id: id);
  }

  Future<void> migrateLegacyDatabaseToActiveAccountIfEmpty() async {
    final activeAccountKey = _activeAccountKey;
    if (activeAccountKey == null) {
      return;
    }

    final databaseDirectory = await getDatabasesPath();
    final legacyPath = join(databaseDirectory, databaseName);
    final activePath = join(databaseDirectory, _databaseNameFor(activeAccountKey));
    if (legacyPath == activePath || !await databaseExists(legacyPath)) {
      return;
    }

    final activeDb = await database;
    final activeTaskCount = Sqflite.firstIntValue(
          await activeDb.rawQuery('SELECT COUNT(*) FROM $tasksTable'),
        ) ??
        0;
    final activeCustomCourseCount = Sqflite.firstIntValue(
          await activeDb.rawQuery(
            'SELECT COUNT(*) FROM $coursesTable '
            'WHERE name NOT IN (${_defaultCoursePlaceholders()}) '
            'OR TRIM(lecturer) != ""',
            List<Object?>.from(defaultCourseNames),
          ),
        ) ??
        0;
    if (activeTaskCount > 0 || activeCustomCourseCount > 0) {
      return;
    }

    Database? legacyDb;
    try {
      legacyDb = await openDatabase(
        legacyPath,
        version: databaseVersion,
        onOpen: (db) async {
          await _createTaskTable(db);
          await _createCourseTable(db);
          await _ensureTaskColumns(db);
          await _ensureCourseColumns(db);
        },
      );
      final legacyTasks = await legacyDb.query(tasksTable);
      final legacyCourses = await legacyDb.query(coursesTable);
      if (legacyTasks.isEmpty && legacyCourses.isEmpty) {
        return;
      }

      await activeDb.transaction((txn) async {
        await txn.delete(tasksTable);
        await txn.delete(coursesTable);

        for (final course in legacyCourses) {
          await txn.insert(
            coursesTable,
            Map<String, Object?>.from(course),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        for (final task in legacyTasks) {
          await txn.insert(
            tasksTable,
            Map<String, Object?>.from(task),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      });
      debugPrint(
        'Migrated legacy SQLite data to ${_databaseNameFor(activeAccountKey)}: '
        'tasks=${legacyTasks.length}, courses=${legacyCourses.length}.',
      );
    } finally {
      await legacyDb?.close();
    }
  }

  Future<void> updateCourse(
    CourseModel course, {
    required String previousName,
  }) async {
    final id = course.id;
    if (id == null) {
      throw ArgumentError('Course id is required for update.');
    }

    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        coursesTable,
        course.toMap(),
        where: 'id = ?',
        whereArgs: [id],
      );

      if (previousName != course.name) {
        await txn.update(
          tasksTable,
          {'course': course.name},
          where: 'course = ?',
          whereArgs: [previousName],
        );
      }
    });
  }

  Future<void> deleteCourse(int id) async {
    final db = await database;
    await db.delete(coursesTable, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> replaceBackupData({
    required List<TaskModel> tasks,
    required List<CourseModel> courses,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(tasksTable);
      await txn.delete(coursesTable);

      for (final course in courses) {
        await txn.insert(
          coursesTable,
          _mapForInsert(course.toMap()),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final task in tasks) {
        await txn.insert(
          tasksTable,
          _mapForInsert(task.toMap()),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> close() async {
    final current = _database;
    if (current != null) {
      await current.close();
      _database = null;
      _openedAccountKey = null;
    }
  }

  static String? _normalizeAccountKey(String? accountKey) {
    final normalizedAccountKey = accountKey?.trim() ?? '';
    return normalizedAccountKey.isEmpty ? null : normalizedAccountKey;
  }

  static String _databaseNameFor(String? accountKey) {
    final normalizedAccountKey = _normalizeAccountKey(accountKey);
    if (normalizedAccountKey == null) {
      return localDatabaseName;
    }

    final suffix = base64Url
        .encode(utf8.encode(normalizedAccountKey))
        .replaceAll('=', '');
    return '$_accountDatabasePrefix$suffix.db';
  }

  static String _defaultCoursePlaceholders() {
    return List.filled(defaultCourseNames.length, '?').join(', ');
  }

  static Future<void> _createTaskTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tasksTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        course TEXT NOT NULL,
        task_type TEXT NOT NULL,
        deadline INTEGER NOT NULL,
        difficulty INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        is_completed INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _createCourseTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $coursesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE,
        lecturer TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )
    ''');
  }

  static Future<void> _ensureTaskColumns(Database db) async {
    await _ensureColumns(db, tasksTable, {
      'title': "TEXT NOT NULL DEFAULT 'Tugas'",
      'course': "TEXT NOT NULL DEFAULT 'Mata Kuliah'",
      'task_type': "TEXT NOT NULL DEFAULT 'Tugas'",
      'deadline': 'INTEGER NOT NULL DEFAULT 0',
      'difficulty': 'INTEGER NOT NULL DEFAULT 3',
      'created_at': 'INTEGER NOT NULL DEFAULT 0',
      'notes': "TEXT NOT NULL DEFAULT ''",
      'is_completed': 'INTEGER NOT NULL DEFAULT 0',
    });
  }

  static Future<void> _ensureCourseColumns(Database db) async {
    await _ensureColumns(db, coursesTable, {
      'name': "TEXT NOT NULL DEFAULT 'Mata Kuliah'",
      'lecturer': "TEXT NOT NULL DEFAULT ''",
      'created_at': 'INTEGER NOT NULL DEFAULT 0',
    });
  }

  static Future<void> _ensureColumns(
    Database db,
    String table,
    Map<String, String> columns,
  ) async {
    final tableInfo = await db.rawQuery('PRAGMA table_info($table)');
    final existingColumns = tableInfo
        .map((column) => column['name'] as String)
        .toSet();

    for (final entry in columns.entries) {
      if (!existingColumns.contains(entry.key)) {
        await db.execute(
          'ALTER TABLE $table ADD COLUMN ${entry.key} ${entry.value}',
        );
      }
    }
  }

  static Future<void> _seedDefaultCourses(Database db) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final batch = db.batch();

    for (final name in defaultCourseNames) {
      batch.insert(coursesTable, {
        'name': name,
        'lecturer': '',
        'created_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }

    await batch.commit(noResult: true);
  }

  static Future<void> _seedCoursesFromTasks(Database db) async {
    final rows = await db.rawQuery(
      'SELECT DISTINCT course FROM $tasksTable WHERE TRIM(course) != ""',
    );

    if (rows.isEmpty) {
      return;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final batch = db.batch();

    for (final row in rows) {
      batch.insert(coursesTable, {
        'name': row['course'] as String,
        'lecturer': '',
        'created_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }

    await batch.commit(noResult: true);
  }

  static Map<String, Object?> _mapForInsert(Map<String, Object?> values) {
    final insertValues = Map<String, Object?>.from(values);
    if (insertValues['id'] == null) {
      insertValues.remove('id');
    }
    return insertValues;
  }
}
