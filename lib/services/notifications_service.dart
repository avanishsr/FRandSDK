import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_headers.dart';
import 'auth_service.dart';
import '../main.dart';

class NotificationsService {
  /// Get notifications count
  Future<Map<String, dynamic>> getNotificationsCount() async {
    try {
      // Backend has no notifications API; approximate with logs length
      final response = await http.get(
        Uri.parse(ApiConfig.logsList()),
        headers: await AuthHeaders.jsonHeaders(),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        int count = 0;
        if (data is List) count = data.length;
        return {'unread_count': count};
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        return {'unread_count': 0};
      } else {
        return {'unread_count': 0};
      }
    } catch (e) {
      return {'unread_count': 0};
    }
  }

  /// Get notifications list
  Future<List<Map<String, dynamic>>> getNotificationsList([int? page, int? limit]) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.logsList()),
        headers: await AuthHeaders.jsonHeaders(),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data.map((e) => e is Map ? e : {'message': e.toString()}));
        }
        return [];
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        return [];
      } else {
        return [];
      }
    } catch (e) {
      throw Exception('Error fetching notifications list: $e');
    }
  }

  /// Mark notification as read
  Future<void> markAsRead(String notificationId) async {
    try {
      // No-op since there is no notifications API in backend
      return;
    } catch (e) {
      throw Exception('Error marking notification as read: $e');
    }
  }

  /// Handle 401 unauthorized errors by logging out and redirecting to login
  static Future<void> _handleUnauthorized() async {
    final authService = AuthService();
    await authService.logout();
    
    // Navigate to login page using global navigator key
    if (navigatorKey.currentContext != null) {
      Navigator.of(navigatorKey.currentContext!).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
    }
  }
}
