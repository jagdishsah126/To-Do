import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const int schemaVersion = 4;

  Database? _db;
  Database? _testDb;
  final uuid = const Uuid();

  Future<Database> get database async {
    if (_testDb != null) return _testDb!;
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  /// Allows tests (using sqflite_common_ffi) to inject an in-memory database.
  void debugSetDatabase(Database? db) {
    _testDb = db;
  }

  Future<Database> _open() async {
    final documents = await getApplicationDocumentsDirectory();
    final dbPath = p.join(documents.path, 'personal_todo.db');

    return openDatabase(
      dbPath,
      version: schemaVersion,
      onCreate: (db, version) => createSchema(db),
      onUpgrade: (db, oldVersion, newVersion) =>
          upgradeSchema(db, oldVersion, newVersion),
    );
  }

  /// Public so the schema logic can be exercised against an in-memory database.
  Future<void> createSchema(Database db) async {
    await _createLatestTables(db);
    await seedDefaultCategories(db);
  }

  Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _upgradeFromV1(db);
    } else {
      if (oldVersion < 3) {
        await _createMissingV3Tables(db);
      }
      if (oldVersion < 4) {
        await _upgradeToV4(db);
      }
    }
    await seedDefaultCategories(db);
  }

  Future<void> _createLatestTables(Database db) async {
    await db.execute('''
      CREATE TABLE tasks (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        scheduled_at TEXT NOT NULL,
        status TEXT NOT NULL,
        priority TEXT NOT NULL DEFAULT 'normal',
        category_id TEXT,
        recurrence_type TEXT NOT NULL DEFAULT 'none',
        recurrence_weekdays TEXT NOT NULL DEFAULT '',
        recurrence_interval INTEGER NOT NULL DEFAULT 1,
        recurrence_end_date TEXT,
        recurrence_max_count INTEGER,
        recurrence_week_ordinal INTEGER,
        reminder_minutes_before INTEGER NOT NULL DEFAULT 0,
        series_id TEXT,
        duration_minutes INTEGER NOT NULL DEFAULT 0,
        original_scheduled_at TEXT,
        recurrence_anchor_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_tasks_scheduled_at ON tasks(scheduled_at)',
    );
    await db.execute('CREATE INDEX idx_tasks_status ON tasks(status)');
    await db.execute('CREATE INDEX idx_tasks_series_id ON tasks(series_id)');
    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color_value INTEGER NOT NULL,
        icon_code_point INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await _createMissingV3Tables(db);
  }

  Future<void> _createMissingV3Tables(Database db) async {
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    );
    final existing = tables.map((r) => r['name'] as String).toSet();

    if (!existing.contains('tags')) {
      await db.execute('''
        CREATE TABLE tags (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          color_value INTEGER NOT NULL DEFAULT 4278193402
        )
      ''');
    }
    if (!existing.contains('task_tags')) {
      await db.execute('''
        CREATE TABLE task_tags (
          task_id TEXT NOT NULL,
          tag_id TEXT NOT NULL,
          PRIMARY KEY (task_id, tag_id)
        )
      ''');
    }
    if (!existing.contains('subtasks')) {
      await db.execute('''
        CREATE TABLE subtasks (
          id TEXT PRIMARY KEY,
          task_id TEXT NOT NULL,
          title TEXT NOT NULL,
          is_completed INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL
        )
      ''');
    }
    if (!existing.contains('task_notes')) {
      await db.execute('''
        CREATE TABLE task_notes (
          id TEXT PRIMARY KEY,
          task_id TEXT NOT NULL,
          content TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT
        )
      ''');
    }
    if (!existing.contains('attachments')) {
      await db.execute('''
        CREATE TABLE attachments (
          id TEXT PRIMARY KEY,
          task_id TEXT NOT NULL,
          file_name TEXT NOT NULL,
          file_path TEXT NOT NULL,
          file_size INTEGER NOT NULL DEFAULT 0,
          mime_type TEXT NOT NULL DEFAULT '',
          created_at TEXT NOT NULL
        )
      ''');
    }
    if (!existing.contains('task_dependencies')) {
      await db.execute('''
        CREATE TABLE task_dependencies (
          task_id TEXT NOT NULL,
          depends_on_task_id TEXT NOT NULL,
          PRIMARY KEY (task_id, depends_on_task_id)
        )
      ''');
    }
  }

  Future<void> _upgradeFromV1(Database db) async {
    final existing = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='tasks'",
    );
    if (existing.isNotEmpty) {
      await db.execute('ALTER TABLE tasks RENAME TO tasks_old');
    }
    await _createLatestTables(db);
    if (existing.isNotEmpty) {
      final columns = (await db.rawQuery('PRAGMA table_info(tasks_old)'))
          .map((r) => r['name'] as String)
          .toSet();
      final priority = columns.contains('priority') ? 'priority' : "'normal'";
      final category =
          columns.contains('category_id') ? 'category_id' : 'NULL';
      final recType = columns.contains('recurrence_type')
          ? 'recurrence_type'
          : "'none'";
      final recDays = columns.contains('recurrence_weekdays')
          ? 'recurrence_weekdays'
          : "''";
      final recInterval = columns.contains('recurrence_interval')
          ? 'recurrence_interval'
          : '1';
      final reminder = columns.contains('reminder_minutes_before')
          ? 'reminder_minutes_before'
          : '0';
      final series = columns.contains('series_id') ? 'series_id' : 'NULL';
      await db.execute('''
        INSERT INTO tasks (
          id, title, description, scheduled_at, status, priority, category_id,
          recurrence_type, recurrence_weekdays, recurrence_interval,
          reminder_minutes_before, series_id, created_at, updated_at
        )
        SELECT
          id, title, description, scheduled_at, status, $priority, $category,
          $recType, $recDays, $recInterval,
          $reminder, $series, created_at, updated_at
        FROM tasks_old
      ''');
      await db.execute('DROP TABLE tasks_old');
    }
  }

  Future<void> _upgradeToV4(Database db) async {
    final info = await db.rawQuery('PRAGMA table_info(tasks)');
    final columns = info.map((r) => r['name'] as String).toSet();
    final additions = <String, String>{
      'recurrence_end_date': 'TEXT',
      'recurrence_max_count': 'INTEGER',
      'recurrence_week_ordinal': 'INTEGER',
      'duration_minutes': 'INTEGER NOT NULL DEFAULT 0',
      'original_scheduled_at': 'TEXT',
      'recurrence_anchor_at': 'TEXT',
    };
    for (final entry in additions.entries) {
      if (!columns.contains(entry.key)) {
        await db.execute(
          'ALTER TABLE tasks ADD COLUMN ${entry.key} ${entry.value}',
        );
      }
    }
    // Older builds used `cancelled` as the archive state.
    await db.execute(
      "UPDATE tasks SET status = 'archived' WHERE status = 'cancelled'",
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tasks_series_id ON tasks(series_id)',
    );
  }

  Future<void> seedDefaultCategories(Database db) async {
    final existing = await db.query('categories', limit: 1);
    if (existing.isNotEmpty) return;

    const defaults = <Map<String, Object>>[
      {'name': 'Personal', 'color': 0xFF1F6F5F},
      {'name': 'College', 'color': 0xFF2F5D8C},
      {'name': 'Study', 'color': 0xFF6B4E71},
      {'name': 'Coding', 'color': 0xFF3D5A40},
      {'name': 'Trading', 'color': 0xFF8B5E34},
      {'name': 'Health', 'color': 0xFFB04A4A},
      {'name': 'Family', 'color': 0xFF4A6FA5},
      {'name': 'Other', 'color': 0xFF5C5C5C},
    ];

    final batch = db.batch();
    for (final item in defaults) {
      batch.insert('categories', {
        'id': uuid.v4(),
        'name': item['name'],
        'color_value': item['color'],
        'icon_code_point': 0xe57f,
      });
    }
    await batch.commit(noResult: true);
  }
}
