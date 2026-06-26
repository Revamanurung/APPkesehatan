import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'main.dart'; // To access FoodLogItem

class DatabaseService {
  static final DatabaseService instance = DatabaseService._init();
  static Database? _database;

  DatabaseService._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('calo_track.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
  }

  Future _createDB(Database db, int version) async {
    // Food Logs Table
    await db.execute('''
      CREATE TABLE food_logs (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        calories INTEGER NOT NULL,
        category TEXT NOT NULL,
        protein INTEGER NOT NULL,
        carbs INTEGER NOT NULL,
        fats INTEGER NOT NULL,
        created_at TEXT
      )
    ''');

    // User Profile Table (for local settings/goals)
    await db.execute('''
      CREATE TABLE user_profiles (
        id TEXT PRIMARY KEY,
        daily_goal INTEGER NOT NULL
      )
    ''');
  }

  // --- Food Logs Operations ---

  Future<void> insertFood(FoodLogItem item) async {
    final db = await instance.database;
    await db.insert(
      'food_logs',
      {
        'id': item.id,
        'name': item.name,
        'calories': item.calories,
        'category': item.category,
        'protein': item.protein,
        'carbs': item.carbs,
        'fats': item.fats,
        'created_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteFood(String id) async {
    final db = await instance.database;
    await db.delete(
      'food_logs',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateFood(FoodLogItem item) async {
    final db = await instance.database;
    await db.update(
      'food_logs',
      {
        'name': item.name,
        'calories': item.calories,
        'category': item.category,
        'protein': item.protein,
        'carbs': item.carbs,
        'fats': item.fats,
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<List<FoodLogItem>> fetchFoodLogs() async {
    final db = await instance.database;
    final result = await db.query('food_logs', orderBy: 'created_at DESC');

    return result.map((json) => FoodLogItem.fromMap(json)).toList();
  }

  Future<void> clearFoodLogs() async {
    final db = await instance.database;
    await db.delete('food_logs');
  }

  Future<void> close() async {
    final db = await instance.database;
    db.close();
  }
}
