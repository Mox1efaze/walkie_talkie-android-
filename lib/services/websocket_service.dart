import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../utils/constants.dart';
import '../models/message_model.dart';

class WebSocketService {
  WebSocketChannel? _channel;
  bool _isConnected = false;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 10;
  static const Duration _reconnectDelay = Duration(seconds: 3);

  String? _userId;
  String? _token;

  // Callbacks
  VoidCallback? onConnected;
  VoidCallback? onDisconnected;
  void Function(MessageModel message)? onMessageReceived;
  void Function(Map<String, dynamic> data)? onTyping;
  void Function(Map<String, dynamic> data)? onStatusUpdate;
  void Function(Map<String, dynamic> data)? onSync;

  bool get isConnected => _isConnected;

  void connect(String userId, {String? token}) {
    _userId = userId;
    _token = token;

    try {
      final uri = Uri.parse(
          '${AppConstants.wsBaseUrl}?userId=$userId');
      _channel = WebSocketChannel.connect(uri);

      _channel!.stream.listen(
        _onData,
        onDone: _onDone,
        onError: _onError,
      );

      _isConnected = true;
      _reconnectAttempts = 0;
      onConnected?.call();
    } catch (e) {
      _scheduleReconnect();
    }
  }

  void _onData(dynamic data) {
    try {
      final json = jsonDecode(data as String) as Map<String, dynamic>;
      final type = json['type'] as String?;

      switch (type) {
        case 'message':
          final message = MessageModel.fromMap(json['data'] as Map<String, dynamic>);
          onMessageReceived?.call(message);
          break;
        case 'typing':
          onTyping?.call(json['data'] as Map<String, dynamic>);
          break;
        case 'status':
          onStatusUpdate?.call(json['data'] as Map<String, dynamic>);
          break;
        case 'ack':
          // Message delivery acknowledgment handled via status
          break;
        case 'sync':
          onSync?.call(json['data'] as Map<String, dynamic>);
          break;
      }
    } catch (e) {
      // Ignore malformed messages
    }
  }

  void _onDone() {
    _isConnected = false;
    onDisconnected?.call();
    _scheduleReconnect();
  }

  void _onError(Object error) {
    _isConnected = false;
    onDisconnected?.call();
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    if (_reconnectAttempts < _maxReconnectAttempts && _userId != null) {
      _reconnectAttempts++;
      _reconnectTimer = Timer(_reconnectDelay, () {
        connect(_userId!, token: _token);
      });
    }
  }

  void sendMessage(MessageModel message) {
    if (_channel != null && _isConnected) {
      _channel!.sink.add(jsonEncode({
        'type': 'message',
        'data': message.toMap(),
      }));
    }
  }

  void sendTyping(String conversationId) {
    if (_channel != null && _isConnected) {
      _channel!.sink.add(jsonEncode({
        'type': 'typing',
        'data': {
          'conversation_id': conversationId,
          'user_id': _userId,
        },
      }));
    }
  }

  void sendAck(String messageId) {
    if (_channel != null && _isConnected) {
      _channel!.sink.add(jsonEncode({
        'type': 'ack',
        'data': {
          'message_id': messageId,
        },
      }));
    }
  }

  void sendReadConv(String conversationId) {
    if (_channel != null && _isConnected) {
      _channel!.sink.add(jsonEncode({
        'type': 'read_conv',
        'data': {
          'conversation_id': conversationId,
        },
      }));
    }
  }

  void disconnect() {
    _reconnectTimer?.cancel();
    _channel?.sink.close();
    _isConnected = false;
  }

  void dispose() {
    disconnect();
  }
}
