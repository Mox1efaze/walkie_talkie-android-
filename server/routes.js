const express = require('express');
const { getDb } = require('./database');
const { v4: uuidv4 } = require('uuid');

const router = express.Router();

// ============ User APIs ============

// Get all users (for searching)
router.get('/users', (req, res) => {
  const db = getDb();
  const users = db.prepare('SELECT id, nickname, avatar_url, is_online FROM users ORDER BY is_online DESC, nickname').all();
  res.json({ code: 0, data: users });
});

// Get user by ID
router.get('/users/:id', (req, res) => {
  const db = getDb();
  const user = db.prepare('SELECT id, nickname, avatar_url, is_online FROM users WHERE id = ?').get(req.params.id);
  if (!user) return res.status(404).json({ code: 404, message: 'User not found' });
  res.json({ code: 0, data: user });
});

// ============ Conversation APIs ============

// Get conversations for a specific user
router.get('/conversations/user/:userId', (req, res) => {
  const db = getDb();
  const conversations = db.prepare(`
    SELECT c.*,
      (SELECT content FROM messages WHERE conversation_id = c.id ORDER BY timestamp DESC LIMIT 1) as last_content,
      (SELECT type FROM messages WHERE conversation_id = c.id ORDER BY timestamp DESC LIMIT 1) as last_type
    FROM conversations c
    WHERE c.user_id = ?
    ORDER BY c.is_starred DESC, c.last_message_time DESC
  `).all(req.params.userId);

  res.json({ code: 0, data: conversations });
});

// Create a new conversation
router.post('/conversations', (req, res) => {
  const { userId, peerId, peerName } = req.body;
  if (!userId || !peerId) {
    return res.status(400).json({ code: 400, message: 'userId and peerId are required' });
  }

  const db = getDb();
  const convId = `conv_${userId}_${peerId}`;
  const now = Date.now();

  // Check if conversation already exists
  const existing = db.prepare('SELECT id FROM conversations WHERE id = ?').get(convId);
  if (existing) {
    return res.json({ code: 0, data: { id: convId, exists: true } });
  }

  db.prepare(`
    INSERT INTO conversations (id, user_id, peer_id, peer_name, peer_avatar, last_message_time, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?)
  `).run(convId, userId, peerId, peerName || peerId, null, now, now);

  res.json({ code: 0, data: { id: convId, exists: false } });
});

// Get conversation detail
router.get('/conversations/:id', (req, res) => {
  const db = getDb();
  const conv = db.prepare('SELECT * FROM conversations WHERE id = ?').get(req.params.id);
  if (!conv) return res.status(404).json({ code: 404, message: 'Conversation not found' });
  res.json({ code: 0, data: conv });
});

// Toggle star conversation
router.post('/conversations/:id/star', (req, res) => {
  const db = getDb();
  const conv = db.prepare('SELECT * FROM conversations WHERE id = ?').get(req.params.id);
  if (!conv) return res.status(404).json({ code: 404, message: 'Conversation not found' });

  const newStarred = conv.is_starred ? 0 : 1;
  db.prepare('UPDATE conversations SET is_starred = ? WHERE id = ?').run(newStarred, req.params.id);
  res.json({ code: 0, data: { is_starred: newStarred } });
});

// Clear chat history
router.delete('/conversations/:id/messages', (req, res) => {
  const db = getDb();
  db.prepare('DELETE FROM messages WHERE conversation_id = ?').run(req.params.id);
  res.json({ code: 0, message: 'Chat history cleared' });
});

// ============ Message APIs ============

// Get messages for a conversation
router.get('/conversations/:id/messages', (req, res) => {
  const db = getDb();
  const limit = parseInt(req.query.limit) || 50;
  const offset = parseInt(req.query.offset) || 0;

  const messages = db.prepare(`
    SELECT * FROM messages
    WHERE conversation_id = ?
    ORDER BY timestamp DESC
    LIMIT ? OFFSET ?
  `).all(req.params.id, limit, offset);

  res.json({ code: 0, data: messages.reverse() });
});

// Send a message (REST fallback)
router.post('/messages', (req, res) => {
  const db = getDb();
  const { conversation_id, sender_id, type, content, duration } = req.body;
  const messageId = uuidv4();
  const timestamp = Date.now();

  db.prepare(`
    INSERT INTO messages (id, conversation_id, sender_id, type, content, timestamp, status, duration, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
  `).run(messageId, conversation_id, sender_id, type || 'text', content || '', timestamp, 'sent', duration || 0, timestamp);

  // Update conversation
  db.prepare('UPDATE conversations SET last_message_time = ? WHERE id = ?').run(timestamp, conversation_id);

  res.json({ code: 0, data: { id: messageId, timestamp } });
});

// ============ Offline Message APIs ============

// Get offline messages for user
router.get('/offline/:userId', (req, res) => {
  const db = getDb();
  const messages = db.prepare(`
    SELECT m.* FROM offline_messages o
    JOIN messages m ON o.message_id = m.id
    WHERE o.user_id = ?
    ORDER BY o.created_at ASC
  `).all(req.params.userId);

  res.json({ code: 0, data: messages });
});

// Clear offline messages
router.delete('/offline/:userId', (req, res) => {
  const db = getDb();
  db.prepare('DELETE FROM offline_messages WHERE user_id = ?').run(req.params.userId);
  res.json({ code: 0, message: 'ok' });
});

// ============ Friend APIs ============

// Get friends list
router.get('/friends/:userId', (req, res) => {
  const db = getDb();
  const friends = db.prepare(`
    SELECT u.*, fr.remark as friend_remark
    FROM friend_relations fr
    JOIN users u ON fr.friend_id = u.id
    WHERE fr.user_id = ?
  `).all(req.params.userId);

  res.json({ code: 0, data: friends });
});

// Add friend
router.post('/friends', (req, res) => {
  const db = getDb();
  const { user_id, friend_id, remark } = req.body;

  db.prepare(`
    INSERT OR REPLACE INTO friend_relations (id, user_id, friend_id, remark, created_at)
    VALUES (?, ?, ?, ?, ?)
  `).run(uuidv4(), user_id, friend_id, remark || null, Date.now());

  res.json({ code: 0, message: 'Friend added' });
});

// ============ Health Check ============

router.get('/health', (req, res) => {
  res.json({ code: 0, message: 'ok', timestamp: Date.now() });
});

module.exports = router;
