import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';

class AuthService {
  static const String _tokenKey = 'auth_token';
  static const String _userDataKey = 'auth_user_data';

  Future<void> requestOtp(String mobileNumber) async {
    final uri = Uri.parse(ApiConfig.authLogin());
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'mobile_number': mobileNumber}),
    );
    
    if (response.statusCode != 200) {
      try {
        final errorData = jsonDecode(response.body);
        throw Exception(errorData['message'] ?? 'Failed to request OTP');
      } catch (_) {
        throw Exception('Failed to request OTP: ${response.statusCode} - ${response.body}');
      }
    }
    
    // Verify response structure matches backend
    try {
      final responseData = jsonDecode(response.body);
      if (responseData['message'] == null) {
        throw Exception('Invalid response format from server');
      }
    } catch (e) {
      throw Exception('Invalid JSON response: ${response.body}');
    }
  }

  Future<void> verifyOtp({required String mobileNumber, required String otp}) async {
    final uri = Uri.parse(ApiConfig.authVerifyOtp());
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'mobile_number': mobileNumber, 'otp': otp}),
    );
    
    // Parse response
    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body);
    } catch (e) {
      throw Exception('Invalid JSON response: ${response.body}');
    }
    
    if (response.statusCode != 200) {
      throw Exception(data['message'] ?? 'Invalid OTP');
    }
    
    // Extract token from response (backend returns token directly, not in data object)
    final token = data['token'];
    if (token == null) {
      throw Exception('Token missing in response: ${response.body}');
    }
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token.toString());
  }

  Future<Map<String, dynamic>> loginWithCredentials({
    required String identifier,
    required String password,
  }) async {
    final uri = Uri.parse(ApiConfig.authUserLogin());
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'identifier': identifier.trim(),
        'password': password,
      }),
    );

    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Invalid response from server');
    }

    if (response.statusCode != 200 || (data['success'] != true)) {
      throw Exception(data['message'] ?? 'Login failed');
    }

    final payload = data['data'];
    if (payload is! Map<String, dynamic>) {
      throw Exception('Malformed login response');
    }

    final token = payload['token'];
    if (token == null || token.toString().isEmpty) {
      throw Exception('Token missing in login response');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token.toString());
    await prefs.setString(_userDataKey, jsonEncode(payload));

    return payload;
  }

  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  Future<Map<String, dynamic>?> getUserData() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userDataKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {
      // swallow json error and clear corrupted data
    }
    await prefs.remove(_userDataKey);
    return null;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userDataKey);
  }
}


