import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import '../utils/constants.dart';
import '../models/message_model.dart';
import '../models/conversation_model.dart';
import '../models/user_model.dart';

class DatabaseService {
  static Database? _database;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB();
    return _database!;
  }

  static Future<Database> _initDB() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, AppConstants.dbName);
    return await openDatabase(
      path,
      version: AppConstants.dbVersion,
      onCreate: _createTables,
      onUpgrade: _upgradeTables,
    );
  }

  static Future<void> _createTables(Database db, int version) async {
    await db.execute('''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        nickname TEXT NOT NULL,
        remark TEXT,
        avatar_url TEXT,
        is_online INTEGER DEFAULT 0,
        is_starred INTEGER DEFAULT 0,
        is_system INTEGER DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE conversations (
        id TEXT PRIMARY KEY,
        peer_id TEXT NOT NULL,
        peer_name TEXT NOT NULL,
        peer_avatar TEXT,
        is_starred INTEGER DEFAULT 0,
        is_system INTEGER DEFAULT 0,
        is_notes INTEGER DEFAULT 0,
        last_message_time INTEGER DEFAULT 0,
        unread_count INTEGER DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE messages (
        id TEXT PRIMARY KEY,
        conversation_id TEXT NOT NULL,
        sender_id TEXT NOT NULL,
        type TEXT NOT NULL DEFAULT 'text',
        content TEXT NOT NULL,
        timestamp INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'sending',
        duration INTEGER DEFAULT 0,
        file_url TEXT,
        local_file_path TEXT,
        latitude REAL,
        longitude REAL,
        file_name TEXT,
        file_size INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE offline_queue (
        id TEXT PRIMARY KEY,
        message_id TEXT NOT NULL,
        conversation_id TEXT NOT NULL,
        retry_count INTEGER DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    // Indexes for performance
    await db.execute(
        'CREATE INDEX idx_messages_conv ON messages(conversation_id)');
    await db.execute(
        'CREATE INDEX idx_messages_timestamp ON messages(timestamp)');
    await db.execute(
        'CREATE INDEX idx_offline_queue_created ON offline_queue(created_at)');
  }

  static Future<void> _upgradeTables(
      Database db, int oldVersion, int newVersion) async {
    // Version 2: add is_notes column
    if (oldVersion < 2) {
      try {
        await db.execute('ALTER TABLE conversations ADD COLUMN is_notes INTEGER DEFAULT 0');
      } catch (e) {
        // Column may already exist
      }
    }
    // Version 3: ensure is_notes column (for databases created at v2 without the column)
    if (oldVersion < 3) {
      try {
        await db.execute('ALTER TABLE conversations ADD COLUMN is_notes INTEGER DEFAULT 0');
      } catch (e) {
        // Column may already exist
      }
    }
  }

  // ============ User Operations ============

  static Future<void> insertOrUpdateUser(UserModel user) async {
    final db = await database;
    await db.insert('users', user.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<UserModel?> getUser(String id) async {
    final db = await database;
    final maps = await db.query('users', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return UserModel.fromMap(maps.first);
  }

  static Future<List<UserModel>> getAllUsers() async {
    final db = await database;
    final maps = await db.query('users', orderBy: 'is_starred DESC, nickname');
    return maps.map((m) => UserModel.fromMap(m)).toList();
  }

  // ============ Conversation Operations ============

  static Future<void> insertOrUpdateConversation(
      ConversationModel conv) async {
    final db = await database;
    await db.insert('conversations', conv.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<ConversationModel?> getConversation(String id) async {
    final db = await database;
    final maps =
        await db.query('conversations', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return ConversationModel.fromMap(maps.first);
  }

  static Future<List<ConversationModel>> getAllConversations() async {
    final db = await database;
    final maps = await db.query(
      'conversations',
      orderBy: 'is_starred DESC, last_message_time DESC',
    );
    final convs = maps.map((m) => ConversationModel.fromMap(m)).toList();

    // Load last message for each conversation
    for (var i = 0; i < convs.length; i++) {
      final msgs = await db.query(
        'messages',
        where: 'conversation_id = ?',
        whereArgs: [convs[i].id],
        orderBy: 'timestamp DESC',
        limit: 1,
      );
      if (msgs.isNotEmpty) {
        convs[i] = convs[i].copyWith(
          lastMessage: MessageModel.fromMap(msgs.first),
        );
      }
    }
    return convs;
  }

  static Future<void> toggleStarConversation(
      String convId, bool isStarred) async {
    final db = await database;
    await db.update(
      'conversations',
      {'is_starred': isStarred ? 1 : 0},
      where: 'id = ?',
      whereArgs: [convId],
    );
  }

  static Future<void> clearUnreadCount(String convId) async {
    final db = await database;
    await db.update(
      'conversations',
      {'unread_count': 0},
      where: 'id = ?',
      whereArgs: [convId],
    );
  }

  // ============ Message Operations ============

  static Future<void> insertMessage(MessageModel message) async {
    final db = await database;
    await db.insert('messages', message.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> updateMessageStatus(
      String messageId, String status) async {
    final db = await database;
    await db.update(
      'messages',
      {'status': status},
      where: 'id = ?',
      whereArgs: [messageId],
    );
  }

  static Future<void> updateMessage(
      String messageId, Map<String, dynamic> values) async {
    final db = await database;
    await db.update(
      'messages',
      values,
      where: 'id = ?',
      whereArgs: [messageId],
    );
  }

  static Future<List<MessageModel>> getMessages(
    String conversationId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final db = await database;
    final maps = await db.query(
      'messages',
      where: 'conversation_id = ?',
      whereArgs: [conversationId],
      orderBy: 'timestamp DESC',
      limit: limit,
      offset: offset,
    );
    return maps.reversed.map((m) => MessageModel.fromMap(m)).toList();
  }

  // ============ Offline Queue Operations ============

  static Future<void> addToOfflineQueue(
      String messageId, String conversationId) async {
    final db = await database;
    await db.insert('offline_queue', {
      'id': messageId,
      'message_id': messageId,
      'conversation_id': conversationId,
      'retry_count': 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  static Future<List<Map<String, dynamic>>> getOfflineQueue() async {
    final db = await database;
    return await db.query(
      'offline_queue',
      orderBy: 'created_at ASC',
    );
  }

  static Future<void> removeFromOfflineQueue(String messageId) async {
    final db = await database;
    await db.delete(
      'offline_queue',
      where: 'message_id = ?',
      whereArgs: [messageId],
    );
  }

  static Future<void> incrementRetryCount(String messageId) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE offline_queue SET retry_count = retry_count + 1 WHERE message_id = ?',
      [messageId],
    );
  }

  static Future<List<MessageModel>> getPendingMessages() async {
    final db = await database;
    final queue = await getOfflineQueue();
    final messages = <MessageModel>[];
    for (final item in queue) {
      final maps = await db.query(
        'messages',
        where: 'id = ?',
        whereArgs: [item['message_id']],
      );
      if (maps.isNotEmpty) {
        messages.add(MessageModel.fromMap(maps.first));
      }
    }
    return messages;
  }

  // ============ Cleanup ============

  static Future<void> deleteOldAudioCache(int beforeTimestamp) async {
    final db = await database;
    await db.delete(
      'messages',
      where:
          'type = ? AND timestamp < ? AND (status = ? OR status = ?)',
      whereArgs: [
        'audio',
        beforeTimestamp,
        AppConstants.msgStatusDelivered,
        AppConstants.msgStatusRead,
      ],
    );
  }

  static Future<void> close() async {
    final db = await database;
    db.close();
    _database = null;
  }
}
