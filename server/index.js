const express = require('express');
const http = require('http');
const cors = require('cors');
const path = require('path');
const multer = require('multer');
const { v4: uuidv4 } = require('uuid');
const { initDatabase } = require('./database');
const { setupWebSocket } = require('./websocket');
const apiRoutes = require('./routes');
const authRoutes = require('./auth');

const PORT = process.env.PORT || 8080;

// Initialize Express app
const app = express();
const server = http.createServer(app);

// Middleware
app.use(cors());
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// File upload configuration for audio files
const audioStorage = multer.diskStorage({
  destination: (req, file, cb) => {
    const uploadDir = path.join(__dirname, 'uploads', 'audio');
    const fs = require('fs');
    fs.mkdirSync(uploadDir, { recursive: true });
    cb(null, uploadDir);
  },
  filename: (req, file, cb) => {
    const ext = path.extname(file.originalname) || '.m4a';
    cb(null, `${uuidv4()}${ext}`);
  }
});

const uploadAudio = multer({
  storage: audioStorage,
  limits: { fileSize: 50 * 1024 * 1024 } // 50MB max
});

// File upload configuration for images
const imageStorage = multer.diskStorage({
  destination: (req, file, cb) => {
    const uploadDir = path.join(__dirname, 'uploads', 'images');
    const fs = require('fs');
    fs.mkdirSync(uploadDir, { recursive: true });
    cb(null, uploadDir);
  },
  filename: (req, file, cb) => {
    const ext = path.extname(file.originalname) || '.jpg';
    cb(null, `${uuidv4()}${ext}`);
  }
});

const uploadImage = multer({
  storage: imageStorage,
  limits: { fileSize: 20 * 1024 * 1024 } // 20MB max
});

// Audio upload endpoint
app.post('/api/upload/audio', uploadAudio.single('audio'), (req, res) => {
  if (!req.file) {
    return res.status(400).json({ code: 400, message: 'No file uploaded' });
  }

  const fileUrl = `/uploads/audio/${req.file.filename}`;
  res.json({
    code: 0,
    data: {
      file_url: fileUrl,
      file_name: req.file.originalname,
      file_size: req.file.size,
      duration: req.body.duration || 0
    }
  });
});

// Image upload endpoint
app.post('/api/upload/image', uploadImage.single('image'), (req, res) => {
  if (!req.file) {
    return res.status(400).json({ code: 400, message: 'No file uploaded' });
  }

  const fileUrl = `/uploads/images/${req.file.filename}`;
  res.json({
    code: 0,
    data: {
      file_url: fileUrl,
      file_name: req.file.originalname,
      file_size: req.file.size,
    }
  });
});

// Serve static files (uploaded audio & images)
app.use('/uploads', express.static(path.join(__dirname, 'uploads')));

// API routes
app.use('/api', apiRoutes);
app.use('/api/auth', authRoutes);

// Initialize database (async) then start server
initDatabase().then(() => {
  // Setup WebSocket
  const wss = setupWebSocket(server);

  // Start server
  server.listen(PORT, () => {
    console.log(`[Server] WalkieTalkie server running on port ${PORT}`);
    console.log(`[Server] WebSocket: ws://localhost:${PORT}/ws`);
    console.log(`[Server] REST API: http://localhost:${PORT}/api`);
  });

  // Graceful shutdown
  process.on('SIGINT', () => {
    console.log('[Server] Shutting down...');
    wss.close();
    server.close();
    process.exit(0);
  });

  process.on('SIGTERM', () => {
    console.log('[Server] Shutting down...');
    wss.close();
    server.close();
    process.exit(0);
  });
}).catch(err => {
  console.error('[Server] Failed to initialize database:', err);
  process.exit(1);
});
