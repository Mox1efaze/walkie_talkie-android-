import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';

class AppConstants {
  static const String appName = 'WalkieTalkie';

  static const int serverPort = 8080;
  static const String _defaultServerIp = '125.208.17.46';
  static String _serverIp = _defaultServerIp;

  /// Load saved server IP from SharedPreferences
  static Future<void> loadServerIp() async {
    final prefs = await SharedPreferences.getInstance();
    _serverIp = prefs.getString('server_ip') ?? _defaultServerIp;
  }

  /// Save a new server IP and apply it
  static Future<void> setServerIp(String ip) async {
    _serverIp = ip;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_ip', ip);
  }

  /// Get the current server IP
  static String get serverIp => _serverIp;

  // WebSocket & API — dynamically resolved at runtime
  static String get wsBaseUrl => 'ws://$_serverIp:$serverPort/ws';
  static String get apiBaseUrl => 'http://$_serverIp:$serverPort/api';

  // Local DB
  static const String dbName = 'walkie_talkie.db';
  static const int dbVersion = 3;

  // Audio
  static const int maxAudioCacheDays = 30;
  static const String audioCacheDir = 'audio_cache';
  static const String audioTempDir = 'audio_temp';

  // Message status
  static const String msgStatusSending = 'sending';
  static const String msgStatusSent = 'sent';
  static const String msgStatusDelivered = 'delivered';
  static const String msgStatusRead = 'read';
  static const String msgStatusFailed = 'failed';

  // Message types
  static const String msgTypeText = 'text';
  static const String msgTypeAudio = 'audio';
  static const String msgTypeImage = 'image';
  static const String msgTypeGif = 'gif';
  static const String msgTypeLocation = 'location';
  static const String msgTypeFile = 'file';
}

class AppColors {
  static const Color primary = Color(0xFFFF7820);
  static const Color primaryDark = Color(0xFFE06600);
  static const Color primaryLight = Color(0xFFFF9944);
  static const Color background = Color(0xFFF5F5F5);
  static const Color white = Colors.white;
  static const Color black = Colors.black;
  static const Color textPrimary = Color(0xFF1A1A1A);
  static const Color textSecondary = Color(0xFF666666);
  static const Color textHint = Color(0xFF999999);
  static const Color divider = Color(0xFFE0E0E0);
  static const Color networkBanner = Color(0xFF1A1A1A);
  static const Color starYellow = Color(0xFFFFCC00);
  static const Color onlineGreen = Color(0xFF4CAF50);
  static const Color sentTimeGray = Color(0xFFAAAAAA);
  static const Color bubbleSent = Color(0xFFFFF0E6);
  static const Color bubbleReceived = Colors.white;
  static const Color sendingOrange = Color(0xFFFF9944);
}
