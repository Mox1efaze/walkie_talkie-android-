const express = require('express');
const { getDb, hashPassword, createNotesConversation } = require('./database');
const { v4: uuidv4 } = require('uuid');

const router = express.Router();

// POST /api/auth/register
router.post('/register', (req, res) => {
  const { username, password, nickname } = req.body;

  if (!username || !password) {
    return res.status(400).json({ code: 400, message: 'Username and password are required' });
  }

  const db = getDb();

  // Check if username already exists
  const existing = db.prepare('SELECT id FROM users WHERE username = ?').get(username);
  if (existing) {
    return res.status(409).json({ code: 409, message: 'Username already exists' });
  }

  const userId = `user_${uuidv4().substring(0, 8)}`;
  const displayName = nickname || username;
  const now = Date.now();

  // Create user
  db.prepare(`
    INSERT INTO users (id, username, password, nickname, created_at)
    VALUES (?, ?, ?, ?, ?)
  `).run(userId, username, hashPassword(password), displayName, now);

  // Create Notes conversation for this user
  const notesConvId = createNotesConversation(userId, displayName);

  res.json({
    code: 0,
    data: {
      id: userId,
      username,
      nickname: displayName,
      notesConversationId: notesConvId,
    }
  });
});

// POST /api/auth/login
router.post('/login', (req, res) => {
  const { username, password } = req.body;

  if (!username || !password) {
    return res.status(400).json({ code: 400, message: 'Username and password are required' });
  }

  const db = getDb();
  const user = db.prepare('SELECT * FROM users WHERE username = ?').get(username);

  if (!user) {
    return res.status(401).json({ code: 401, message: 'Invalid username or password' });
  }

  if (user.password !== hashPassword(password)) {
    return res.status(401).json({ code: 401, message: 'Invalid username or password' });
  }

  // Get user's conversations
  const conversations = db.prepare(`
    SELECT * FROM conversations WHERE user_id = ? ORDER BY last_message_time DESC
  `).all(user.id);

  res.json({
    code: 0,
    data: {
      id: user.id,
      username: user.username,
      nickname: user.nickname,
      conversations,
    }
  });
});

// GET /api/auth/users - search for users to chat with
router.get('/users', (req, res) => {
  const { query } = req.query;
  const db = getDb();

  let users;
  if (query) {
    users = db.prepare(`
      SELECT id, nickname, avatar_url, is_online FROM users
      WHERE username LIKE ? OR nickname LIKE ?
      LIMIT 20
    `).all(`%${query}%`, `%${query}%`);
  } else {
    users = db.prepare(`
      SELECT id, nickname, avatar_url, is_online FROM users
      ORDER BY is_online DESC, nickname
      LIMIT 50
    `).all();
  }

  res.json({ code: 0, data: users });
});

module.exports = router;
