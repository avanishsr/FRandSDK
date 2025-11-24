import 'package:shared_preferences/shared_preferences.dart';

class AuthHeaders {
  static const String _tokenKey = 'auth_token';

  static Future<Map<String, String>> jsonHeaders() async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
      // Debug: Print first/last 10 chars of token to verify it's being retrieved
      print('AuthHeaders: Token found (${token.length} chars)');
    } else {
      print('AuthHeaders: No token found in SharedPreferences');
    }
    return headers;
  }
}


