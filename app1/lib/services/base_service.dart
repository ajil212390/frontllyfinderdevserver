import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Shared base URL and common HTTP utilities used by all service classes.
class BaseService {
  static const String _accessTokenKey = 'apiAccessToken';
  static String? _accessToken;

  static Future<void> storeAccessToken(String? token) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized = token?.trim() ?? '';
    if (normalized.isEmpty) {
      _accessToken = null;
      await prefs.remove(_accessTokenKey);
      return;
    }
    _accessToken = normalized;
    await prefs.setString(_accessTokenKey, normalized);
  }

  static void restoreAccessToken(String? token) {
    final normalized = token?.trim() ?? '';
    _accessToken = normalized.isEmpty ? null : normalized;
  }

  static Future<Map<String, String>> authenticatedHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    _accessToken ??= prefs.getString(_accessTokenKey);
    return {
      ...jsonHeaders,
      if (_accessToken != null && _accessToken!.isNotEmpty)
        'Authorization': 'Bearer $_accessToken',
    };
  }

  static String get baseUrl {
    const fromEnv = String.fromEnvironment('API_BASE_URL', defaultValue: '');
    if (fromEnv.isNotEmpty) {
      final normalized = fromEnv.replaceAll(RegExp(r'/+$'), '');
      final base = normalized.endsWith('/api') ? normalized : '$normalized/api';
      if (!base.startsWith('https://') && !base.startsWith('http://')) {
        throw StateError('API_BASE_URL must use HTTP or HTTPS');
      }
      return base;
    }
    return 'http://179.197.242.241/api';
  }

  /// Decodes a response body as UTF-8 JSON.

  static dynamic decodeJson(http.Response response) {
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  /// Decodes a list response body as UTF-8 JSON.
  static List<Map<String, dynamic>> decodeJsonList(http.Response response) {
    return List<Map<String, dynamic>>.from(decodeJson(response));
  }

  static Map<String, String> get jsonHeaders =>
      {
        'Content-Type': 'application/json',
        if (_accessToken != null && _accessToken!.isNotEmpty)
          'Authorization': 'Bearer $_accessToken',
      };
}
