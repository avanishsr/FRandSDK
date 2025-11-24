import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_headers.dart';

class DashboardService {
  Future<Map<String, dynamic>> getDashboardCounts() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.dashboardCounts()),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to load dashboard counts: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching dashboard counts: $e');
    }
  }

  Future<Map<String, dynamic>> getVisitorStats() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.dashboardVisitorStats()),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to load visitor stats: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching visitor stats: $e');
    }
  }

  Future<Map<String, dynamic>> getEmployeeStats() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.dashboardEmployeeStats()),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to load employee stats: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching employee stats: $e');
    }
  }

  Future<Map<String, dynamic>> getLabourStats() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.dashboardLabourStats()),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to load labour stats: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching labour stats: $e');
    }
  }

  Future<Map<String, dynamic>> getEmployeeDashboard() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.dashboardEmployee()),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to load employee dashboard: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching employee dashboard: $e');
    }
  }
}

