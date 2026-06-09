import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:http/http.dart' as http;
import '../models/message_model.dart';
import '../models/conversation_model.dart';
import '../models/user_model.dart';
import '../services/database_service.dart';
import '../services/websocket_service.dart';
import '../services/audio_service.dart';
import '../services/network_service.dart';
import '../utils/constants.dart';

class ChatProvider extends ChangeNotifier {
  final WebSocketService _wsService = WebSocketService();
  final AudioService audioService = AudioService();
  final NetworkService networkService = NetworkService();

  String _userId = 'current_user';
  String _userNickname = '我';

  List<ConversationModel> _conversations = [];
  List<MessageModel> _currentMessages = [];
  ConversationModel? _currentConversation;
  bool _isLoading = false;
  bool _isSpeakerMode = false;
  String? _searchQuery;

  List<ConversationModel> get conversations =>
      _searchQuery != null && _searchQuery!.isNotEmpty
          ? _conversations
              .where((c) =>
                  c.peerName.toLowerCase().contains(_searchQuery!.toLowerCase()))
              .toList()
          : _conversations;

  List<ConversationModel> get starredConversations =>
      _conversations.where((c) => c.isStarred).toList();

  List<ConversationModel> get normalConversations =>
      _conversations.where((c) => !c.isStarred && !c.isSystemSession && !c.isNotes && !c.id.startsWith('notes_')).toList();

  List<ConversationModel> get systemConversations =>
      _conversations.where((c) => c.isSystemSession).toList();

  List<ConversationModel> get notesConversations =>
      _conversations.where((c) => c.isNotes || c.id.startsWith('notes_')).toList();

  List<MessageModel> get currentMessages => _currentMessages;
  ConversationModel? get currentConversation => _currentConversation;
  bool get isLoading => _isLoading;
  bool get isSpeakerMode => _isSpeakerMode;
  String get userId => _userId;
  String get userNickname => _userNickname;

  WebSocketService get wsService => _wsService;

  ChatProvider() {
    _wsService.onMessageReceived = _handleIncomingMessage;
    _wsService.onSync = _handleSyncData;
    _wsService.onConnected = () {
      _retryOfflineMessages();
      notifyListeners();
    };
    networkService.onNetworkRestored = () {
      _retryOfflineMessages();
    };
  }

  // ============ Initialization ============

  Future<void> initialize(String userId, {String nickname = '我'}) async {
    _userId = userId;
    _userNickname = nickname;
    _isLoading = true;
    notifyListeners();

    // Load whatever is in local DB first
    await loadConversations();
    // Ensure "我的笔记" conversation exists
    try {
      await _ensureNotesConversation();
    } catch (e) {
      debugPrint('[ChatProvider] Failed to ensure notes conversation: $e');
    }
    // Connect WebSocket — server will push sync data on connect
    _connectWebSocket();

    _isLoading = false;
    notifyListeners();
  }

  void _connectWebSocket() {
    _wsService.connect(_userId);
  }

  /// Ensure "我的笔记" conversation exists in local DB
  Future<void> _ensureNotesConversation() async {
    final notesConvId = 'notes_$_userId';
    final exists = _conversations.any((c) => c.id == notesConvId);
    if (!exists) {
      final notesConv = ConversationModel(
        id: notesConvId,
        peerId: _userId,
        peerName: '我的笔记',
        isNotes: true,
      );
      await DatabaseService.insertOrUpdateConversation(notesConv);
      _conversations.insert(0, notesConv);
      notifyListeners();
      debugPrint('[Notes] Created notes conversation: $notesConvId');
    }
  }

  /// Set user info (called after login)
  void setUserInfo(String userId, String nickname) {
    _userId = userId;
    _userNickname = nickname;
  }

  /// Handle full data sync from the server via WebSocket
  Future<void> _handleSyncData(Map<String, dynamic> data) async {
    try {
      // Always refresh — clear and reload
      // 1. Save users
      final users = data['users'] as List<dynamic>?;
      if (users != null) {
        for (final u in users) {
          await DatabaseService.insertOrUpdateUser(
            UserModel.fromMap(u as Map<String, dynamic>),
          );
        }
      }

      // 2. Save conversations
      final conversations = data['conversations'] as List<dynamic>?;
      if (conversations != null) {
        // Clear existing conversations first to avoid duplicates
        final db = await DatabaseService.database;
        await db.delete('conversations');

        for (final c in conversations) {
          final conv = ConversationModel(
            id: c['id'] ?? '',
            peerId: c['peer_id'] ?? '',
            peerName: c['peer_name'] ?? '',
            peerAvatar: c['peer_avatar'],
            isStarred: (c['is_starred'] ?? 0) == 1,
            isSystemSession: (c['is_system'] ?? 0) == 1,
            isNotes: (c['is_notes'] ?? 0) == 1,
            lastMessageTime: c['last_message_time'] ?? 0,
            unreadCount: c['unread_count'] ?? 0,
          );
          await DatabaseService.insertOrUpdateConversation(conv);
        }
      }

      // 3. Save messages
      final messages = data['messages'] as List<dynamic>?;
      if (messages != null) {
        final db = await DatabaseService.database;
        await db.delete('messages');
        for (final m in messages) {
          await DatabaseService.insertMessage(
            MessageModel.fromMap(m as Map<String, dynamic>),
          );
        }
      }

      // Reload conversations into view
      await loadConversations();
      // Re-ensure notes conversation in case sync cleared it
      await _ensureNotesConversation();
      debugPrint('[Sync] Synced ${users?.length ?? 0} users, ${conversations?.length ?? 0} convs, ${messages?.length ?? 0} msgs');
    } catch (e) {
      debugPrint('[Sync] Error saving sync data: $e');
    }
  }

  // ============ Conversation Operations ============

  Future<void> loadConversations() async {
    _conversations = await DatabaseService.getAllConversations();
    notifyListeners();
  }

  Future<void> toggleStarConversation(String convId) async {
    final idx = _conversations.indexWhere((c) => c.id == convId);
    if (idx == -1) return;

    final conv = _conversations[idx];
    final newStarred = !conv.isStarred;
    _conversations[idx] = conv.copyWith(isStarred: newStarred);
    await DatabaseService.toggleStarConversation(convId, newStarred);
    notifyListeners();
  }

  void setSearchQuery(String? query) {
    _searchQuery = query;
    notifyListeners();
  }

  /// Create a conversation with a user
  Future<String?> createConversation(
      String peerId, String peerName) async {
    try {
      final apiBase = AppConstants.apiBaseUrl.replaceAll('/api', '');
      final res = await http
          .post(
            Uri.parse('$apiBase/api/conversations'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'userId': _userId,
              'peerId': peerId,
              'peerName': peerName,
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final body = jsonDecode(res.body);
        if (body['code'] == 0) {
          final convId = body['data']['id'];
          // Refresh from server
          _wsService.disconnect();
          _wsService.connect(_userId);
          return convId;
        }
      }
    } catch (e) {
      debugPrint('[ChatProvider] Failed to create conversation: $e');
    }
    return null;
  }

  // ============ Message Operations ============

  Future<void> loadMessages(String conversationId) async {
    _isLoading = true;
    notifyListeners();

    // Update current conversation
    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx >= 0) {
      _currentConversation = _conversations[idx];
    }

    _currentMessages = await DatabaseService.getMessages(conversationId);
    _isLoading = false;
    notifyListeners();
  }

  /// Clear unread count for a conversation (when user opens it)
  Future<void> clearUnreadCount(String conversationId) async {
    await DatabaseService.clearUnreadCount(conversationId);
    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx >= 0) {
      _conversations[idx] = _conversations[idx].copyWith(unreadCount: 0);
      notifyListeners();
    }
    // Also notify the server to reset unread count
    if (networkService.isConnected) {
      _wsService.sendReadConv(conversationId);
    }
  }

  Future<void> sendTextMessage(String conversationId, String text) async {
    if (text.trim().isEmpty) return;

    final message = MessageModel(
      id: const Uuid().v4(),
      conversationId: conversationId,
      senderId: _userId,
      type: AppConstants.msgTypeText,
      content: text.trim(),
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: networkService.isConnected
          ? AppConstants.msgStatusSent
          : AppConstants.msgStatusSending,
    );

    await _sendMessage(message);
  }

  Future<void> sendAudioMessage(
      String conversationId, String filePath, int duration) async {
    String? fileUrl;

    // Upload audio to server if online
    if (networkService.isConnected) {
      fileUrl = await _uploadAudio(filePath);
    }

    debugPrint('[Audio] Sending audio: duration=$duration, fileUrl=$fileUrl');

    final message = MessageModel(
      id: const Uuid().v4(),
      conversationId: conversationId,
      senderId: _userId,
      type: AppConstants.msgTypeAudio,
      content: '音频消息',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: networkService.isConnected
          ? AppConstants.msgStatusSent
          : AppConstants.msgStatusSending,
      duration: duration,
      localFilePath: filePath,
      fileUrl: fileUrl,
    );

    await _sendMessage(message);
  }

  /// Pick and send an image message
  Future<void> sendImageMessage(String conversationId, String filePath) async {
    String? fileUrl;

    // Upload image to server if online
    if (networkService.isConnected) {
      fileUrl = await _uploadImage(filePath);
    }

    final message = MessageModel(
      id: const Uuid().v4(),
      conversationId: conversationId,
      senderId: _userId,
      type: AppConstants.msgTypeImage,
      content: '图片消息',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      status: networkService.isConnected
          ? AppConstants.msgStatusSent
          : AppConstants.msgStatusSending,
      localFilePath: networkService.isConnected ? null : filePath,
      fileUrl: fileUrl,
    );

    await _sendMessage(message);
  }

  Future<void> _sendMessage(MessageModel message) async {
    // Save locally
    await DatabaseService.insertMessage(message);

    // Deduplicate: avoid adding same message twice
    if (!_currentMessages.any((m) => m.id == message.id)) {
      _currentMessages.add(message);
    }

    // Update conversation preview
    await _updateConversationPreview(message);

    final isNotesConv = message.conversationId == 'notes_$_userId';
    if (isNotesConv) {
      // Notes: save to server via HTTP
      await _saveNoteToServer(message);
    } else if (networkService.isConnected) {
      // Normal chat: send via WebSocket
      _wsService.sendMessage(message);
    } else {
      // Offline: queue for retry
      await DatabaseService.addToOfflineQueue(
          message.id, message.conversationId);
    }

    notifyListeners();
  }

  /// Save a note message to the server
  Future<void> _saveNoteToServer(MessageModel message) async {
    try {
      final apiBase = AppConstants.apiBaseUrl.replaceAll('/api', '');
      await http
          .post(
            Uri.parse('$apiBase/api/notes'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'userId': _userId,
              'message': message.toMap(),
            }),
          )
          .timeout(const Duration(seconds: 5));
      debugPrint('[Notes] Saved note to server: ${message.id}');
    } catch (e) {
      debugPrint('[Notes] Failed to save note to server: $e');
    }
  }

  /// Upload audio file to server and return the accessible URL
  Future<String?> _uploadAudio(String filePath) async {
    try {
      final apiBase = AppConstants.apiBaseUrl.replaceAll('/api', '');
      final uri = Uri.parse('$apiBase/api/upload/audio');
      final request = http.MultipartRequest('POST', uri);
      request.files.add(
        await http.MultipartFile.fromPath('audio', filePath),
      );
      request.fields['duration'] = '0';

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
      );
      final responseBody = await streamedResponse.stream.bytesToString();
      final body = jsonDecode(responseBody);

      if (body['code'] == 0) {
        final relativeUrl = body['data']['file_url'] as String;
        final fullUrl = '$apiBase$relativeUrl';
        debugPrint('[Audio] Uploaded: $fullUrl');
        return fullUrl;
      } else {
        debugPrint('[Audio] Upload failed: ${body['message']}');
      }
    } catch (e) {
      debugPrint('[Audio] Upload error: $e');
    }
    return null;
  }

  /// Upload image file to server and return the accessible URL
  Future<String?> _uploadImage(String filePath) async {
    try {
      final apiBase = AppConstants.apiBaseUrl.replaceAll('/api', '');
      final uri = Uri.parse('$apiBase/api/upload/image');
      final request = http.MultipartRequest('POST', uri);
      request.files.add(
        await http.MultipartFile.fromPath('image', filePath),
      );

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 30),
      );
      final responseBody = await streamedResponse.stream.bytesToString();
      final body = jsonDecode(responseBody);

      if (body['code'] == 0) {
        final relativeUrl = body['data']['file_url'] as String;
        final fullUrl = '$apiBase$relativeUrl';
        debugPrint('[Image] Uploaded: $fullUrl');
        return fullUrl;
      } else {
        debugPrint('[Image] Upload failed: ${body['message']}');
      }
    } catch (e) {
      debugPrint('[Image] Upload error: $e');
    }
    return null;
  }

  Future<void> _updateConversationPreview(MessageModel message) async {
    final idx =
        _conversations.indexWhere((c) => c.id == message.conversationId);
    if (idx >= 0) {
      _conversations[idx] = _conversations[idx].copyWith(
        lastMessage: message,
        lastMessageTime: message.timestamp,
      );
      // Re-sort conversations
      _conversations.sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));
    }
  }

  void _handleIncomingMessage(MessageModel message) {
    // Debug: log audio message details
    if (message.isAudio) {
      debugPrint('[Audio] Received: id=${message.id}, duration=${message.duration}, fileUrl=${message.fileUrl}, localPath=${message.localFilePath}');
    }

    // Only add to current view if this message belongs to the active conversation
    final isCurrentConv = _currentConversation?.id == message.conversationId;

    if (isCurrentConv) {
      // Deduplicate: avoid adding same message twice
      if (!_currentMessages.any((m) => m.id == message.id)) {
        _currentMessages.add(message);
      }
    }
    DatabaseService.insertMessage(message);
    _updateConversationPreview(message);

    // Increment unread count only if not currently viewing this conversation
    if (!isCurrentConv) {
      _incrementUnreadCount(message.conversationId);
    }

    notifyListeners();
  }

  void _incrementUnreadCount(String convId) {
    final idx = _conversations.indexWhere((c) => c.id == convId);
    if (idx >= 0) {
      _conversations[idx] = _conversations[idx].copyWith(
        unreadCount: _conversations[idx].unreadCount + 1,
      );
    }
  }

  // ============ Offline Retry ============

  Future<void> _retryOfflineMessages() async {
    final pendingMessages = await DatabaseService.getPendingMessages();
    for (final message in pendingMessages) {
      _wsService.sendMessage(message);

      await DatabaseService.updateMessageStatus(
          message.id, AppConstants.msgStatusSent);
      await DatabaseService.removeFromOfflineQueue(message.id);

      final idx = _currentMessages.indexWhere((m) => m.id == message.id);
      if (idx >= 0) {
        _currentMessages[idx] =
            _currentMessages[idx].copyWith(status: AppConstants.msgStatusSent);
      }
    }
    if (pendingMessages.isNotEmpty) {
      notifyListeners();
    }
  }

  Future<void> retrySingleMessage(String messageId) async {
    final idx = _currentMessages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;

    final message = _currentMessages[idx];
    if (!networkService.isConnected) return;

    _currentMessages[idx] =
        _currentMessages[idx].copyWith(status: AppConstants.msgStatusSending);
    notifyListeners();

    _wsService.sendMessage(message);

    await DatabaseService.updateMessageStatus(
        messageId, AppConstants.msgStatusSent);
    await DatabaseService.removeFromOfflineQueue(messageId);

    _currentMessages[idx] =
        _currentMessages[idx].copyWith(status: AppConstants.msgStatusSent);
    notifyListeners();
  }

  // ============ Settings ============

  void toggleSpeakerMode() {
    _isSpeakerMode = !_isSpeakerMode;
    audioService.setSpeakerMode(_isSpeakerMode);
    notifyListeners();
  }

  Future<void> clearChatHistory(String conversationId) async {
    final db = await DatabaseService.database;
    await db.delete(
      'messages',
      where: 'conversation_id = ?',
      whereArgs: [conversationId],
    );
    _currentMessages.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _wsService.dispose();
    audioService.dispose();
    networkService.dispose();
    super.dispose();
  }
}
