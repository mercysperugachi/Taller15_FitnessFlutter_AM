import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('fitness_history.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(path, version: 1, onCreate: _createDB);
  }

Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE activities (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        distance REAL NOT NULL,
        calories REAL NOT NULL,
        duration_minutes INTEGER NOT NULL,
        route_points TEXT -- NUEVA COLUMNA PARA GUARDAR EL JSON DE LA RUTA
      )
    ''');
  }

  // CREATE
  Future<int> insertActivity(Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert('activities', row);
  }

  // READ ALL
  Future<List<Map<String, dynamic>>> getAllActivities() async {
    final db = await instance.database;
    return await db.query('activities', orderBy: 'id DESC');
  }

  // DELETE
  Future<int> deleteActivity(int id) async {
    final db = await instance.database;
    return await db.delete('activities', where: 'id = ?', whereArgs: [id]);
  }
}