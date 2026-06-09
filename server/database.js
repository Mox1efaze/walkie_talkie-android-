const initSqlJs = require('sql.js');
const path = require('path');
const fs = require('fs');
const crypto = require('crypto');

const DB_PATH = path.join(__dirname, 'walkie_talkie.db');

let db;
let SQL;

function hashPassword(password) {
  return crypto.createHash('sha256').update(password).digest('hex');
}

// ── sql.js wrapper: mimics better-sqlite3 API ──

function saveDb() {
  try {
    const data = db.export();
    fs.writeFileSync(DB_PATH, Buffer.from(data));
  } catch (e) {
    console.error('[DB] save error:', e.message);
  }
}

/** Prepare a statement and return { get, all, run } helpers */
function prepare(sql) {
  const stmt = db.prepare(sql);
  return {
    get(...params) {
      try {
        const sanitized = params.map(p => p === undefined ? null : p);
        stmt.bind(sanitized);
        let row;
        if (stmt.step()) row = stmt.getAsObject();
        stmt.free();
        return row;
      } catch (e) { stmt.free(); throw e; }
    },
    all(...params) {
      try {
        const sanitized = params.map(p => p === undefined ? null : p);
        stmt.bind(sanitized);
        const rows = [];
        while (stmt.step()) rows.push(stmt.getAsObject());
        stmt.free();
        return rows;
      } catch (e) { stmt.free(); throw e; }
    },
    run(...params) {
      try {
        // sql.js cannot bind undefined; convert to null
        const sanitized = params.map(p => p === undefined ? null : p);
        stmt.bind(sanitized);
        stmt.step();
        stmt.free();
        saveDb();
      } catch (e) { stmt.free(); throw e; }
    },
  };
}

function exec(sql) {
  db.exec(sql);
  saveDb();
}

// ── Initialization ──

async function initDatabase() {
  SQL = await initSqlJs();

  if (fs.existsSync(DB_PATH)) {
    const buffer = fs.readFileSync(DB_PATH);
    db = new SQL.Database(buffer);
    console.log('[DB] Loaded existing database');
  } else {
    db = new SQL.Database();
    console.log('[DB] Created new database');
  }

  db.run('PRAGMA journal_mode = MEMORY');
  db.run('PRAGMA foreign_keys = ON');

  db.exec(`
    CREATE TABLE IF NOT EXISTS users (
      id TEXT PRIMARY KEY,
      username TEXT UNIQUE NOT NULL,
      password TEXT NOT NULL,
      nickname TEXT NOT NULL,
      remark TEXT,
      avatar_url TEXT,
      is_online INTEGER DEFAULT 0,
      is_starred INTEGER DEFAULT 0,
      is_system INTEGER DEFAULT 0,
      created_at INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS conversations (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      peer_id TEXT NOT NULL,
      peer_name TEXT NOT NULL,
      peer_avatar TEXT,
      is_starred INTEGER DEFAULT 0,
      is_system INTEGER DEFAULT 0,
      is_notes INTEGER DEFAULT 0,
      last_message_time INTEGER DEFAULT 0,
      unread_count INTEGER DEFAULT 0,
      created_at INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS messages (
      id TEXT PRIMARY KEY,
      conversation_id TEXT NOT NULL,
      sender_id TEXT NOT NULL,
      type TEXT NOT NULL DEFAULT 'text',
      content TEXT NOT NULL,
      timestamp INTEGER NOT NULL,
      status TEXT NOT NULL DEFAULT 'sent',
      duration INTEGER DEFAULT 0,
      file_url TEXT,
      local_file_path TEXT,
      latitude REAL,
      longitude REAL,
      file_name TEXT,
      file_size INTEGER,
      created_at INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS offline_messages (
      id TEXT PRIMARY KEY,
      message_id TEXT NOT NULL,
      conversation_id TEXT NOT NULL,
      user_id TEXT NOT NULL,
      retry_count INTEGER DEFAULT 0,
      created_at INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS friend_relations (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      friend_id TEXT NOT NULL,
      remark TEXT,
      created_at INTEGER NOT NULL,
      UNIQUE(user_id, friend_id)
    );

    CREATE INDEX IF NOT EXISTS idx_messages_conv ON messages(conversation_id);
    CREATE INDEX IF NOT EXISTS idx_messages_timestamp ON messages(timestamp);
    CREATE INDEX IF NOT EXISTS idx_offline_user ON offline_messages(user_id);
    CREATE INDEX IF NOT EXISTS idx_friend_user ON friend_relations(user_id);
    CREATE INDEX IF NOT EXISTS idx_conversations_user ON conversations(user_id);
  `);

  saveDb();
  migrateIfNeeded();
  seedDemoData();

  console.log('[DB] Database initialized');
  return db;
}

function migrateIfNeeded() {
  // Add columns that might be missing from older schemas
  const tableInfo = prepare('PRAGMA table_info(conversations)').all();
  const convCols = tableInfo.map(r => r.name);

  if (!convCols.includes('user_id')) {
    exec("ALTER TABLE conversations ADD COLUMN user_id TEXT DEFAULT 'current_user'");
  }
  if (!convCols.includes('is_notes')) {
    exec('ALTER TABLE conversations ADD COLUMN is_notes INTEGER DEFAULT 0');
  }

  const userInfo = prepare('PRAGMA table_info(users)').all();
  const userCols = userInfo.map(r => r.name);

  if (!userCols.includes('username')) {
    exec('ALTER TABLE users ADD COLUMN username TEXT');
  }
  if (!userCols.includes('password')) {
    exec('ALTER TABLE users ADD COLUMN password TEXT');
  }

  // Set defaults for existing null values
  const defaultHash = hashPassword('123456');
  prepare("UPDATE users SET password = ? WHERE password IS NULL").run(defaultHash);
  prepare("UPDATE users SET username = id WHERE username IS NULL").run();
}

function seedDemoData() {
  const count = prepare('SELECT COUNT(*) as count FROM users').get();
  if (count && count.count > 0) return;

  const now = Date.now();
  const { v4: uuidv4 } = require('uuid');

  // Demo users
  const users = [
    { id: 'current_user', username: 'me', password: '123456', nickname: '我', is_online: 1 },
    { id: 'user_test2', username: 'test2', password: '123456', nickname: '测试账号', is_online: 0 },
    { id: 'user_alice', username: 'alice', password: '123456', nickname: 'Alice Chen', is_online: 1 },
    { id: 'user_bob', username: 'bob', password: '123456', nickname: 'Bob Wang', is_online: 0 },
    { id: 'user_carol', username: 'carol', password: '123456', nickname: 'Carol Li', is_online: 1 },
    { id: 'user_david', username: 'david', password: '123456', nickname: 'David Zhang', is_online: 0 },
  ];

  for (const u of users) {
    prepare(`
      INSERT INTO users (id, username, password, nickname, remark, avatar_url, is_online, is_starred, is_system, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `).run(u.id, u.username, hashPassword(u.password), u.nickname, null, u.avatar_url, u.is_online, 0, 0, now);
  }

  // Seed conversations
  const convs = [
    { id: 'conv_alice', user_id: 'current_user', peer_id: 'user_alice', peer_name: 'Alice Chen', is_starred: 1 },
    { id: 'conv_bob', user_id: 'current_user', peer_id: 'user_bob', peer_name: 'Bob Wang' },
    { id: 'conv_carol', user_id: 'current_user', peer_id: 'user_carol', peer_name: 'Carol Li', is_system: 1 },
    { id: 'conv_david', user_id: 'current_user', peer_id: 'user_david', peer_name: 'David Zhang' },
    { id: 'conv_notes_current_user', user_id: 'current_user', peer_id: 'notes', peer_name: 'Notes', is_notes: 1 },
  ];

  for (const c of convs) {
    prepare(`
      INSERT INTO conversations (id, user_id, peer_id, peer_name, peer_avatar, is_starred, is_system, is_notes, last_message_time, unread_count, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `).run(c.id, c.user_id, c.peer_id, c.peer_name, null, c.is_starred || 0, c.is_system || 0, c.is_notes || 0, now - 60000, Math.floor(Math.random() * 5), now);
  }

  // Seed messages
  const messageTemplates = [
    { conv: 'conv_alice', sender: 'user_alice', type: 'text', content: '明天下午的会议别忘了' },
    { conv: 'conv_alice', sender: 'current_user', type: 'text', content: '好的，我会准时参加' },
    { conv: 'conv_alice', sender: 'current_user', type: 'audio', content: '音频消息', duration: 12 },
    { conv: 'conv_bob', sender: 'user_bob', type: 'text', content: '项目进度怎么样了？' },
    { conv: 'conv_bob', sender: 'current_user', type: 'text', content: '正在进行最后的测试' },
    { conv: 'conv_carol', sender: 'user_carol', type: 'text', content: '欢迎使用 WalkieTalkie 官方频道！' },
    { conv: 'conv_david', sender: 'user_david', type: 'text', content: '周末一起打球？' },
    { conv: 'conv_david', sender: 'current_user', type: 'text', content: '好啊，老时间老地方' },
  ];

  messageTemplates.forEach((m, i) => {
    const timeOffset = now - (messageTemplates.length - i) * 300000;
    prepare(`
      INSERT INTO messages (id, conversation_id, sender_id, type, content, timestamp, status, duration, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    `).run(uuidv4(), m.conv, m.sender, m.type, m.content, timeOffset, 'delivered', m.duration || 0, timeOffset);
  });

  console.log('[DB] Demo data seeded');
}

function createNotesConversation(userId, nickname) {
  const { v4: uuidv4 } = require('uuid');
  const convId = `notes_${userId}`;
  const now = Date.now();

  const existing = prepare('SELECT id FROM conversations WHERE id = ?').get(convId);
  if (existing) return convId;

  prepare(`
    INSERT INTO conversations (id, user_id, peer_id, peer_name, is_notes, last_message_time, created_at)
    VALUES (?, ?, ?, ?, 1, ?, ?)
  `).run(convId, userId, 'notes', `${nickname}的笔记`, now, now);

  return convId;
}

function getDb() {
  if (!db) throw new Error('Database not initialized');
  return { prepare, exec };
}

module.exports = { initDatabase, getDb, hashPassword, createNotesConversation };
