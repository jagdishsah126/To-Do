import 'package:personal_todo/data/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> openTestDatabase() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppDatabase.schemaVersion,
      onCreate: (db, version) => AppDatabase.instance.createSchema(db),
      onUpgrade: (db, oldVersion, newVersion) =>
          AppDatabase.instance.upgradeSchema(db, oldVersion, newVersion),
    ),
  );
  AppDatabase.instance.debugSetDatabase(db);
  return db;
}

Future<void> closeTestDatabase(Database db) async {
  AppDatabase.instance.debugSetDatabase(null);
  await db.close();
}
