// Import for jsonDecode
import 'dart:convert';

/// Utility class for parsing API responses
class ApiResponseParser {
  /// Parse attendance list from API response
  /// Handles different response structures:
  /// - Direct array: [...]
  /// - Object with data array: { data: [...] }
  /// - Object with success and data: { success: true, data: [...] }
  static List<Map<String, dynamic>> parseAttendanceList(dynamic data) {
    if (data == null) return [];

    if (data is List) {
      return List<Map<String, dynamic>>.from(
        data.map((item) => item is Map ? Map<String, dynamic>.from(item) : {}),
      );
    }

    if (data is Map) {
      // Handle { data: [...] }
      if (data['data'] != null) {
        if (data['data'] is List) {
          return List<Map<String, dynamic>>.from(
            data['data'].map((item) => item is Map ? Map<String, dynamic>.from(item) : {}),
          );
        } else if (data['data'] is Map) {
          return [Map<String, dynamic>.from(data['data'])];
        }
      }

      // Handle { success: true, data: [...] }
      if (data['success'] == true && data['data'] != null) {
        if (data['data'] is List) {
          return List<Map<String, dynamic>>.from(
            data['data'].map((item) => item is Map ? Map<String, dynamic>.from(item) : {}),
          );
        }
      }
    }

    return [];
  }

  /// Parse generic API response
  static Map<String, dynamic> parseResponse(dynamic data) {
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return {};
  }

  /// Extract error message from API response
  static String extractErrorMessage(dynamic responseBody, int statusCode) {
    try {
      if (responseBody is Map) {
        return responseBody['message']?.toString() ?? 
               responseBody['error']?.toString() ?? 
               'Server error ($statusCode)';
      }
      if (responseBody is String) {
        try {
          final parsed = Map<String, dynamic>.from(
            jsonDecode(responseBody) as Map,
          );
          return parsed['message']?.toString() ?? 
                 parsed['error']?.toString() ?? 
                 'Server error ($statusCode)';
        } catch (_) {
          return 'Server error ($statusCode): $responseBody';
        }
      }
    } catch (e) {
      // Fallback to generic error
    }
    return 'Server error ($statusCode)';
  }
}

