import 'package:flutter/material.dart'; // Para acceder a Icons.x.codePoint si es necesario
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/chat_session.dart';
import '../models/project.dart';

class DatabaseService {
  static Database? _database;
  static const String _dbName = 'chat_assistant_v3.db'; // Subimos versión para limpiar
  static const String _sessionsTable = 'sessions';
  static const String _messagesTable = 'messages';
  static const String _projectsTable = 'projects';

  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    return await openDatabase(
      path,
      version: 3, // Versión actualizada
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    // Tabla Proyectos (Con columna icon)
    await db.execute('''
      CREATE TABLE $_projectsTable (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color INTEGER NOT NULL,
        icon INTEGER NOT NULL
      )
    ''');

    // Tabla Sesiones
    await db.execute('''
      CREATE TABLE $_sessionsTable (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        lastMessage TEXT,
        timestamp TEXT NOT NULL,
        isPinned INTEGER DEFAULT 0,
        projectId TEXT,
        initialModel TEXT,
        FOREIGN KEY (projectId) REFERENCES $_projectsTable (id) ON DELETE SET NULL
      )
    ''');

    // Tabla Mensajes
    await db.execute('''
      CREATE TABLE $_messagesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sessionId TEXT NOT NULL,
        content TEXT NOT NULL,
        isBot INTEGER NOT NULL,
        timestamp TEXT NOT NULL,
        attachmentPath TEXT,
        attachmentType TEXT,
        FOREIGN KEY (sessionId) REFERENCES $_sessionsTable (id) ON DELETE CASCADE
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      // Migración simple: añadir columna icon si no existe
      try {
        await db.execute('ALTER TABLE $_projectsTable ADD COLUMN icon INTEGER DEFAULT ${Icons.folder.codePoint}');
      } catch (e) {
        // Si la tabla no existía, no pasa nada, el onCreate se encarga si se borró la app
      }
    }
  }

  // ============== PROYECTOS ==============

  Future<void> createProject(Project project) async {
    final db = await database;
    await db.insert(_projectsTable, project.toMap());
  }

  Future<List<Project>> getProjects() async {
    final db = await database;
    final res = await db.query(_projectsTable, orderBy: 'name ASC');
    return res.map((e) => Project.fromMap(e)).toList();
  }

  Future<void> deleteProject(String id) async {
    final db = await database;
    // Primero ponemos en null los chats que pertenecían a este proyecto (seguridad extra)
    await db.update(_sessionsTable, {'projectId': null}, where: 'projectId = ?', whereArgs: [id]);
    await db.delete(_projectsTable, where: 'id = ?', whereArgs: [id]);
  }

  // ============== SESIONES ==============

  Future<void> saveSession(ChatSession session) async {
    final db = await database;
    await db.insert(
      _sessionsTable,
      session.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<ChatSession>> getSessionsByProject(String? projectId) async {
    final db = await database;
    String whereClause = projectId == null ? 'projectId IS NULL' : 'projectId = ?';
    List<dynamic> whereArgs = projectId == null ? [] : [projectId];

    final List<Map<String, dynamic>> maps = await db.query(
      _sessionsTable,
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'isPinned DESC, timestamp DESC',
    );

    return List.generate(maps.length, (i) => ChatSession.fromMap(maps[i]));
  }

  // ... (Resto de métodos saveMessage, deleteMessage, etc. se mantienen igual que antes)
  // Inclúyelos aquí para que el archivo compile, son los mismos que te pasé en la respuesta anterior.

  Future<void> saveMessage({
    required String sessionId,
    required String content,
    required bool isBot,
    required DateTime timestamp,
    String? attachmentPath,
  }) async {
    final db = await database;
    await db.insert(_messagesTable, {
      'sessionId': sessionId,
      'content': content,
      'isBot': isBot ? 1 : 0,
      'timestamp': timestamp.toIso8601String(),
      'attachmentPath': attachmentPath,
    });
    await updateSessionLastMessage(sessionId, content);
  }

  Future<void> updateSessionLastMessage(String sessionId, String lastMessage) async {
    final db = await database;
    await db.update(
      _sessionsTable,
      {'lastMessage': lastMessage, 'timestamp': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<List<Map<String, dynamic>>> getMessages(String sessionId) async {
    final db = await database;
    return await db.query(_messagesTable, where: 'sessionId = ?', whereArgs: [sessionId], orderBy: 'timestamp DESC');
  }

  Future<void> deleteMessages(String sessionId) async {
    final db = await database;
    await db.delete(_messagesTable, where: 'sessionId = ?', whereArgs: [sessionId]);
  }

  Future<void> deleteSession(String id) async {
    final db = await database;
    await db.delete(_sessionsTable, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> toggleSessionPin(String sessionId) async {
    final db = await database;
    final maps = await db.query(_sessionsTable, where: 'id = ?', whereArgs: [sessionId], limit: 1);
    if(maps.isNotEmpty){
      final current = maps.first['isPinned'] == 1;
      await db.update(_sessionsTable, {'isPinned': current ? 0 : 1}, where: 'id = ?', whereArgs: [sessionId]);
    }
  }

  Future<int> getMessageCount(String sessionId) async {
    final db = await database;
    return Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $_messagesTable WHERE sessionId = ?', [sessionId])) ?? 0;
  }

  Future<Map<String, dynamic>> getStatistics() async {
    return {'sessionCount': 0, 'messageCount': 0};
  }
}