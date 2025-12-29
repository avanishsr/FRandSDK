import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import 'auth_headers.dart';

class AuthService {
  static const String _tokenKey = 'auth_token';
  static const String _userDataKey = 'auth_user_data';
  static const String _selectedRoleKey = 'selected_role';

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
    } catch (e) {
      throw Exception('Invalid response from server: ${response.body}');
    }

    if (response.statusCode != 200) {
      // Handle different error response formats
      String errorMessage = 'Login failed';
      if (data['message'] != null) {
        errorMessage = data['message'].toString();
      } else if (data['error'] != null) {
        errorMessage = data['error'].toString();
      } else if (response.statusCode == 401) {
        errorMessage = 'Invalid credentials';
      } else if (response.statusCode == 403) {
        errorMessage = data['message'] ?? 'Account is inactive';
      } else if (response.statusCode == 404) {
        errorMessage = 'User not found';
      }
      throw Exception(errorMessage);
    }

    if (data['success'] != true) {
      throw Exception(data['message'] ?? 'Login failed');
    }

    final payload = data['data'];
    if (payload is! Map<String, dynamic>) {
      throw Exception('Malformed login response: missing data field');
    }

    final token = payload['token'];
    if (token == null || token.toString().isEmpty) {
      throw Exception('Token missing in login response');
    }

    // Ensure userName exists (may be null for visitor users)
    // Set default values for missing fields to prevent null errors
    if (payload['userName'] == null) {
      payload['userName'] = payload['userType'] == 'visitor' 
          ? payload['mobileNumber']?.toString() ?? 'Visitor'
          : null;
    }

    // Enforce that only Employee users can log in from the mobile app
    final userType = (payload['userType'] ?? '').toString().toLowerCase();
    final roles = payload['roles'];
    String primaryRole = '';
    if (roles is List && roles.isNotEmpty) {
      primaryRole = roles.first.toString().toLowerCase();
    }

    final isEmployeeByType = userType == 'employee' || userType == 'e';
    final isEmployeeByRole = primaryRole == 'employee' || primaryRole == 'e';

    if (!isEmployeeByType && !isEmployeeByRole) {
      // Do not persist token/user data for non-employee users
      throw Exception('Only employee logins are allowed on this app');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token.toString());
    await prefs.setString(_userDataKey, jsonEncode(payload));

    return payload;
  }

  Future<void> setSelectedRole(String role) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedRoleKey, role);
  }

  Future<String?> getSelectedRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_selectedRoleKey);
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
    // Keep user data for notification filtering even when logged out
    // This allows notifications to be filtered based on last logged-in user
    // await prefs.remove(_userDataKey);
    await prefs.remove(_selectedRoleKey);
  }

  Future<void> changePassword({
    required String employeeId,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final uri = Uri.parse(ApiConfig.changePassword());
    final headers = await AuthHeaders.jsonHeaders();
    
    final response = await http.post(
      uri,
      headers: headers,
      body: jsonEncode({
        'employee_id': employeeId,
        'new_password': newPassword,
        'confirm_password': confirmPassword,
      }),
    ).timeout(const Duration(seconds: 15));

    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (e) {
      throw Exception('Invalid response from server: ${response.body}');
    }

    if (response.statusCode != 200) {
      String errorMessage = 'Password change failed';
      if (data['message'] != null) {
        errorMessage = data['message'].toString();
      } else if (response.statusCode == 400) {
        errorMessage = 'Invalid request. Please check your input.';
      } else if (response.statusCode == 401) {
        errorMessage = 'Session expired. Please login again.';
        await logout();
      } else if (response.statusCode == 404) {
        errorMessage = 'Employee not found';
      } else if (response.statusCode == 500) {
        errorMessage = data['message'] ?? 'Server error. Please try again later.';
      }
      throw Exception(errorMessage);
    }

    // Check if response contains success message
    if (data['message'] == null && response.statusCode == 200) {
      // Some APIs might return success without explicit message
      return;
    }
  }
}


