-- WalkieTalkie Database Schema
-- Compatible with MySQL / PostgreSQL / SQLite

-- Users table
CREATE TABLE users (
    id VARCHAR(64) PRIMARY KEY,
    nickname VARCHAR(128) NOT NULL,
    remark VARCHAR(128),
    avatar_url TEXT,
    is_online INTEGER DEFAULT 0,
    is_starred INTEGER DEFAULT 0,
    is_system INTEGER DEFAULT 0,
    created_at BIGINT NOT NULL
);

-- Friend relations
CREATE TABLE friend_relations (
    id VARCHAR(64) PRIMARY KEY,
    user_id VARCHAR(64) NOT NULL,
    friend_id VARCHAR(64) NOT NULL,
    remark VARCHAR(128),
    created_at BIGINT NOT NULL,
    UNIQUE(user_id, friend_id)
);

-- Conversations
CREATE TABLE conversations (
    id VARCHAR(64) PRIMARY KEY,
    peer_id VARCHAR(64) NOT NULL,
    peer_name VARCHAR(128) NOT NULL,
    peer_avatar TEXT,
    is_starred INTEGER DEFAULT 0,
    is_system INTEGER DEFAULT 0,
    last_message_time BIGINT DEFAULT 0,
    unread_count INTEGER DEFAULT 0,
    created_at BIGINT NOT NULL
);

-- Messages (core table)
CREATE TABLE messages (
    id VARCHAR(64) PRIMARY KEY,
    conversation_id VARCHAR(64) NOT NULL,
    sender_id VARCHAR(64) NOT NULL,
    type VARCHAR(16) NOT NULL DEFAULT 'text',
        -- types: text, audio, image, gif, location, file
    content TEXT NOT NULL,
    timestamp BIGINT NOT NULL,
    status VARCHAR(16) NOT NULL DEFAULT 'sending',
        -- statuses: sending, sent, delivered, read, failed
    duration INTEGER DEFAULT 0,
        -- audio duration in seconds
    file_url TEXT,
    local_file_path TEXT,
    latitude REAL,
    longitude REAL,
    file_name VARCHAR(256),
    file_size INTEGER,
    created_at BIGINT NOT NULL
);

-- Offline message queue
CREATE TABLE offline_messages (
    id VARCHAR(64) PRIMARY KEY,
    message_id VARCHAR(64) NOT NULL,
    conversation_id VARCHAR(64) NOT NULL,
    user_id VARCHAR(64) NOT NULL,
    retry_count INTEGER DEFAULT 0,
    created_at BIGINT NOT NULL
);

-- Indexes
CREATE INDEX idx_messages_conv ON messages(conversation_id);
CREATE INDEX idx_messages_timestamp ON messages(timestamp);
CREATE INDEX idx_offline_user ON offline_messages(user_id);
CREATE INDEX idx_friend_user ON friend_relations(user_id);
CREATE INDEX idx_messages_status ON messages(status);
