const WebSocket = require('ws');
const { getDb } = require('./database');
const { v4: uuidv4 } = require('uuid');

// Store connected clients: userId -> WebSocket
const clients = new Map();

function setupWebSocket(server) {
  const wss = new WebSocket.Server({ server, path: '/ws' });

  wss.on('connection', (ws, req) => {
    const url = new URL(req.url, `http://${req.headers.host}`);
    const userId = url.searchParams.get('userId') || 'unknown';

    // Store client connection
    clients.set(userId, ws);

    // Update user online status
    const db = getDb();
    db.prepare('UPDATE users SET is_online = 1 WHERE id = ?').run(userId);

    console.log(`[WS] User ${userId} connected. Total: ${clients.size}`);

    // Send offline messages
    sendOfflineMessages(userId, ws);

    ws.on('message', (data) => {
      try {
        const message = JSON.parse(data.toString());
        handleMessage(userId, message, ws);
      } catch (e) {
        console.error('[WS] Invalid message:', e.message);
      }
    });

    ws.on('close', () => {
      clients.delete(userId);
      db.prepare('UPDATE users SET is_online = 0 WHERE id = ?').run(userId);
      console.log(`[WS] User ${userId} disconnected. Total: ${clients.size}`);
    });

    ws.on('error', (err) => {
      console.error(`[WS] Error for ${userId}:`, err.message);
      clients.delete(userId);
    });

    // Send welcome message
    ws.send(JSON.stringify({
      type: 'connected',
      data: { userId, timestamp: Date.now() }
    }));

    // Send initial data (users + conversations + messages) to sync the client
    sendInitialData(userId, ws);
  });

  return wss;
}

function handleMessage(senderId, message, ws) {
  const { type, data } = message;

  switch (type) {
    case 'message':
      handleChatMessage(senderId, data, ws);
      break;
    case 'typing':
      handleTyping(senderId, data);
      break;
    case 'ack':
      handleAck(senderId, data);
      break;
    case 'read_conv':
      handleReadConversation(senderId, data);
      break;
    default:
      ws.send(JSON.stringify({
        type: 'error',
        data: { message: `Unknown message type: ${type}` }
      }));
  }
}

function handleChatMessage(senderId, data, ws) {
  const db = getDb();

  // Save message to database
  const messageId = data.id || uuidv4();
  const convId = data.conversation_id;

  db.prepare(`
    INSERT OR REPLACE INTO messages (id, conversation_id, sender_id, type, content, timestamp, status, duration, file_url, local_file_path, latitude, longitude, file_name, file_size, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  `).run(
    messageId,
    convId,
    senderId,
    data.type || 'text',
    data.content || '',
    data.timestamp || Date.now(),
    'delivered',
    data.duration || 0,
    data.file_url || null,
    data.local_file_path || null,
    data.latitude || null,
    data.longitude || null,
    data.file_name || null,
    data.file_size || null,
    Date.now()
  );

  console.log(`[WS] Message ${messageId}: type=${data.type}, duration=${data.duration}, conv=${convId}`);

  // Update conversation last message time
  db.prepare('UPDATE conversations SET last_message_time = ? WHERE id = ?')
    .run(data.timestamp || Date.now(), convId);

  // Get conversation to find the recipient
  const conv = db.prepare('SELECT * FROM conversations WHERE id = ?').get(convId);

  // Send acknowledgment to sender
  ws.send(JSON.stringify({
    type: 'ack',
    data: { message_id: messageId, status: 'delivered' }
  }));

  // For notes conversations, don't forward to anyone
  if (conv && conv.is_notes) return;

  // Forward message to recipient if online
  if (conv && conv.peer_id && conv.peer_id !== 'notes') {
    // Find the recipient: if sender is the conversation owner, peer is the recipient
    const convOwnerId = conv.user_id;
    const targetUserId = senderId === convOwnerId ? conv.peer_id : convOwnerId;

    // Ensure recipient has a conversation entry for this chat
    const recipientConv = db.prepare('SELECT id FROM conversations WHERE user_id = ? AND peer_id = ?').get(targetUserId, convOwnerId);
    if (!recipientConv) {
      const senderInfo = db.prepare('SELECT nickname, avatar_url FROM users WHERE id = ?').get(convOwnerId);
      db.prepare(`
        INSERT OR IGNORE INTO conversations (id, user_id, peer_id, peer_name, peer_avatar, last_message_time, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
      `).run(convId, targetUserId, convOwnerId, senderInfo ? senderInfo.nickname : convOwnerId, senderInfo ? senderInfo.avatar_url : null, data.timestamp || Date.now(), Date.now());
    }

    const recipientWs = clients.get(targetUserId);
    if (recipientWs && recipientWs.readyState === WebSocket.OPEN) {
      recipientWs.send(JSON.stringify({
        type: 'message',
        data: { ...data, id: messageId, status: 'delivered' }
      }));
    } else {
      // Store as offline message for the recipient
      db.prepare(`
        INSERT INTO offline_messages (id, message_id, conversation_id, user_id, retry_count, created_at)
        VALUES (?, ?, ?, ?, 0, ?)
      `).run(uuidv4(), messageId, convId, targetUserId, Date.now());
    }
  }
}

function handleTyping(senderId, data) {
  const conversationId = data.conversation_id;
  const db = getDb();
  const conv = db.prepare('SELECT * FROM conversations WHERE id = ?').get(conversationId);

  if (conv) {
    const targetUserId = senderId === 'current_user' ? conv.peer_id : 'current_user';
    const recipientWs = clients.get(targetUserId);

    if (recipientWs && recipientWs.readyState === WebSocket.OPEN) {
      recipientWs.send(JSON.stringify({
        type: 'typing',
        data: { conversation_id: conversationId, user_id: senderId }
      }));
    }
  }
}

function handleAck(senderId, data) {
  const db = getDb();
  db.prepare('UPDATE messages SET status = ? WHERE id = ?')
    .run('read', data.message_id);

  // Notify the original sender that message was read
  const msg = db.prepare('SELECT * FROM messages WHERE id = ?').get(data.message_id);
  if (msg) {
    const conv = db.prepare('SELECT * FROM conversations WHERE id = ?').get(msg.conversation_id);
    if (conv) {
      const targetUserId = senderId === 'current_user' ? conv.peer_id : 'current_user';
      const senderWs = clients.get(targetUserId);
      if (senderWs && senderWs.readyState === WebSocket.OPEN) {
        senderWs.send(JSON.stringify({
          type: 'status',
          data: { message_id: data.message_id, status: 'read' }
        }));
      }
    }
  }
}

function sendOfflineMessages(userId, ws) {
  const db = getDb();
  const offlineMessages = db.prepare(`
    SELECT m.* FROM offline_messages o
    JOIN messages m ON o.message_id = m.id
    WHERE o.user_id = ?
    ORDER BY o.created_at ASC
  `).all(userId);

  for (const msg of offlineMessages) {
    ws.send(JSON.stringify({
      type: 'message',
      data: msg
    }));
  }

  // Clear offline messages
  db.prepare('DELETE FROM offline_messages WHERE user_id = ?').run(userId);
}

function sendInitialData(userId, ws) {
  try {
    const db = getDb();

    // Get all users except password
    const users = db.prepare('SELECT id, username, nickname, remark, avatar_url, is_online, is_starred, is_system, created_at FROM users ORDER BY is_online DESC, nickname').all();

    // Get conversations where user is the owner
    const conversations = db.prepare(`
      SELECT c.*,
        (SELECT content FROM messages WHERE conversation_id = c.id ORDER BY timestamp DESC LIMIT 1) as last_content,
        (SELECT type FROM messages WHERE conversation_id = c.id ORDER BY timestamp DESC LIMIT 1) as last_type
      FROM conversations c
      WHERE c.user_id = ?
      ORDER BY c.is_starred DESC, c.last_message_time DESC
    `).all(userId);

    // Also get conversations where this user is the peer (initiated by other users)
    const peerConvs = db.prepare(`
      SELECT c.*,
        (SELECT content FROM messages WHERE conversation_id = c.id ORDER BY timestamp DESC LIMIT 1) as last_content,
        (SELECT type FROM messages WHERE conversation_id = c.id ORDER BY timestamp DESC LIMIT 1) as last_type
      FROM conversations c
      WHERE c.peer_id = ? AND c.user_id != ? AND c.is_notes = 0
    `).all(userId, userId);

    // Normalize peer conversations: create a mirrored entry for the recipient
    for (const conv of peerConvs) {
      const peerId = conv.user_id;
      const peerInfo = db.prepare('SELECT nickname, avatar_url FROM users WHERE id = ?').get(peerId);

      // Skip if user already has a conversation with this peer
      const alreadyExists = conversations.some(c => c.peer_id === peerId);
      if (!alreadyExists) {
        // Create a mirrored conversation entry for this user's perspective (keep same ID so messages match)
        const now = Date.now();
        db.prepare(`
          INSERT OR IGNORE INTO conversations (id, user_id, peer_id, peer_name, peer_avatar, last_message_time, created_at)
          VALUES (?, ?, ?, ?, ?, ?, ?)
        `).run(conv.id, userId, peerId, peerInfo ? peerInfo.nickname : peerId, peerInfo ? peerInfo.avatar_url : null, conv.last_message_time || now, conv.created_at || now);

        conversations.push({
          ...conv,
          user_id: userId,
          peer_id: peerId,
          peer_name: peerInfo ? peerInfo.nickname : peerId,
          peer_avatar: peerInfo ? peerInfo.avatar_url : null,
        });
      }
    }

    // Get messages for this user's conversations
    const convIds = conversations.map(c => c.id);
    let messages = [];
    if (convIds.length > 0) {
      const placeholders = convIds.map(() => '?').join(',');
      messages = db.prepare(`
        SELECT * FROM messages WHERE conversation_id IN (${placeholders}) ORDER BY timestamp ASC
      `).all(...convIds);
    }

    ws.send(JSON.stringify({
      type: 'sync',
      data: {
        users,
        conversations,
        messages
      }
    }));

    console.log(`[WS] Initial data sent to ${userId}: ${users.length} users, ${conversations.length} conversations, ${messages.length} messages`);
  } catch (e) {
    console.error('[WS] Failed to send initial data:', e.message);
  }
}

function handleReadConversation(userId, data) {
  const db = getDb();
  const convId = data.conversation_id;
  if (convId) {
    db.prepare('UPDATE conversations SET unread_count = 0 WHERE (user_id = ? OR peer_id = ?) AND id = ?')
      .run(userId, userId, convId);
    console.log(`[WS] User ${userId} read conversation ${convId}`);
  }
}

function sendMessageToUser(userId, message) {
  const ws = clients.get(userId);
  if (ws && ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify(message));
    return true;
  }
  return false;
}

function getConnectedUsers() {
  return Array.from(clients.keys());
}

module.exports = { setupWebSocket, sendMessageToUser, getConnectedUsers };
