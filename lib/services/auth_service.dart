import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/constants.dart';

class AuthService {
  static const String _userIdKey = 'user_id';
  static const String _usernameKey = 'username';
  static const String _nicknameKey = 'nickname';

  static String get apiBase => AppConstants.apiBaseUrl.replaceAll('/api', '');

  /// Try to restore a previous login session
  static Future<Map<String, String>?> tryRestoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString(_userIdKey);
    final username = prefs.getString(_usernameKey);
    final nickname = prefs.getString(_nicknameKey);
    if (userId != null && userId.isNotEmpty) {
      return {
        'id': userId,
        'username': username ?? '',
        'nickname': nickname ?? '',
      };
    }
    return null;
  }

  /// Login with username and password
  static Future<Map<String, dynamic>> login(
      String username, String password) async {
    final res = await http
        .post(
          Uri.parse('$apiBase/api/auth/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'username': username, 'password': password}),
        )
        .timeout(const Duration(seconds: 10));

    final body = jsonDecode(res.body);
    if (res.statusCode != 200 || body['code'] != 0) {
      throw Exception(body['message'] ?? 'Login failed');
    }

    final data = body['data'];
    // Save session
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userIdKey, data['id']);
    await prefs.setString(_usernameKey, data['username']);
    await prefs.setString(_nicknameKey, data['nickname']);

    return {
      'id': data['id'],
      'username': data['username'],
      'nickname': data['nickname'],
      'conversations': data['conversations'] ?? [],
    };
  }

  /// Register a new user
  static Future<Map<String, dynamic>> register(
      String username, String password, String nickname) async {
    final res = await http
        .post(
          Uri.parse('$apiBase/api/auth/register'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'username': username,
            'password': password,
            'nickname': nickname,
          }),
        )
        .timeout(const Duration(seconds: 10));

    final body = jsonDecode(res.body);
    if (res.statusCode != 200 || body['code'] != 0) {
      throw Exception(body['message'] ?? 'Registration failed');
    }

    final data = body['data'];
    // Save session
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userIdKey, data['id']);
    await prefs.setString(_usernameKey, data['username']);
    await prefs.setString(_nicknameKey, data['nickname']);

    return {
      'id': data['id'],
      'username': data['username'],
      'nickname': data['nickname'],
    };
  }

  /// Logout
  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userIdKey);
    await prefs.remove(_usernameKey);
    await prefs.remove(_nicknameKey);
  }

  /// Search for users
  static Future<List<Map<String, dynamic>>> searchUsers(String query) async {
    final res = await http
        .get(Uri.parse('$apiBase/api/auth/users?query=$query'))
        .timeout(const Duration(seconds: 5));

    if (res.statusCode == 200) {
      final body = jsonDecode(res.body);
      if (body['code'] == 0) {
        return List<Map<String, dynamic>>.from(body['data']);
      }
    }
    return [];
  }
}
