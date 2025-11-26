import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_headers.dart';
import 'auth_service.dart';
import '../main.dart';

class AttendanceService {
  /// Get today's attendance status
  Future<Map<String, dynamic>> getTodayAttendance({String? employeeId}) async {
    try {
      final today = DateTime.now();
      final date = '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      final response = await http.get(
        Uri.parse(ApiConfig.mobileAttendanceList(date: date)),
        headers: await AuthHeaders.jsonHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<Map<String, dynamic>> attendanceList = [];
        
        // Parse response data
        if (data is List) {
          attendanceList = List<Map<String, dynamic>>.from(data);
        } else if (data is Map && data['data'] != null) {
          attendanceList = List<Map<String, dynamic>>.from(data['data']);
        }

        // Filter by employee_id if provided
        if (employeeId != null && employeeId.isNotEmpty) {
          attendanceList = attendanceList.where((record) {
            final recordEmployeeId = record['attendee_id']?.toString() ?? 
                                   record['employee_id']?.toString() ?? '';
            return recordEmployeeId == employeeId.toString();
          }).toList();
        }

        // Find the most recent record with in_time (for check-in) or the latest record
        Map<String, dynamic>? latestRecord;
        DateTime? inTime;
        DateTime? outTime;

        if (attendanceList.isNotEmpty) {
          // Sort by in_time descending to get the latest check-in
          attendanceList.sort((a, b) {
            final aIn = a['in_time'];
            final bIn = b['in_time'];
            if (aIn == null && bIn == null) return 0;
            if (aIn == null) return 1;
            if (bIn == null) return -1;
            try {
              return DateTime.parse(bIn.toString()).compareTo(DateTime.parse(aIn.toString()));
            } catch (e) {
              return 0;
            }
          });

          latestRecord = attendanceList.first;
          final inVal = latestRecord['in_time'];
          final outVal = latestRecord['out_time'];
          
          if (inVal != null) {
            try {
              inTime = DateTime.parse(inVal.toString());
            } catch (e) {
              // Try alternative format
              inTime = DateTime.tryParse(inVal.toString());
            }
          }
          if (outVal != null) {
            try {
              outTime = DateTime.parse(outVal.toString());
            } catch (e) {
              // Try alternative format
              outTime = DateTime.tryParse(outVal.toString());
            }
          }
        }

        return {
          'has_attendance': inTime != null || outTime != null,
          'check_in_time': inTime?.toIso8601String(),
          'check_out_time': outTime?.toIso8601String(),
        };
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        throw Exception('Failed to load today\'s attendance: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching today\'s attendance: $e');
    }
  }

  /// Get monthly attendance summary
  /// Calculates directly from attendance records to avoid join issues
  Future<Map<String, dynamic>> getMonthSummary([String? month, String? employeeId]) async {
    try {
      if (employeeId == null || employeeId.isEmpty) {
        return {
          'present_days': 0,
          'total_hours': 0.0,
        };
      }

      // Build month range
      DateTime now = DateTime.now();
      if (month != null && month.length >= 7) {
        // expected format YYYY-MM
        final parts = month.split('-');
        final y = int.tryParse(parts[0]) ?? now.year;
        final m = int.tryParse(parts[1]) ?? now.month;
        now = DateTime(y, m, 1);
      }
      final start = DateTime(now.year, now.month, 1);
      final end = DateTime(now.year, now.month + 1, 0);

      // Fetch attendance records for each day in the month
      final Set<String> uniqueDates = {};
      double totalHours = 0.0;

      for (var day = start; day.isBefore(end) || day.isAtSameMomentAs(end); day = day.add(const Duration(days: 1))) {
        try {
          final dateStr = '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
          
          // Fetch attendance list for this date
          final headers = await AuthHeaders.jsonHeaders();
          final response = await http.get(
            Uri.parse(ApiConfig.mobileAttendanceList(date: dateStr)),
            headers: headers,
          );

          if (response.statusCode == 200) {
            final data = jsonDecode(response.body);
            List<Map<String, dynamic>> attendanceList = [];
            
            if (data is List) {
              attendanceList = List<Map<String, dynamic>>.from(data);
            } else if (data is Map && data['data'] != null) {
              attendanceList = List<Map<String, dynamic>>.from(data['data']);
            }

            // Filter by employee_id
            attendanceList = attendanceList.where((record) {
              final recordEmployeeId = record['attendee_id']?.toString() ?? 
                                     record['employee_id']?.toString() ?? '';
              return recordEmployeeId == employeeId.toString();
            }).toList();

            // Process records for this day
            bool hasCompleteAttendance = false;
            for (var record in attendanceList) {
              final inTime = record['in_time'];
              final outTime = record['out_time'];
              
              // Count as present day if has both in and out time
              if (inTime != null && outTime != null) {
                hasCompleteAttendance = true;
                
                // Calculate hours
                try {
                  final inDateTime = DateTime.parse(inTime.toString());
                  final outDateTime = DateTime.parse(outTime.toString());
                  final duration = outDateTime.difference(inDateTime);
                  totalHours += duration.inMinutes / 60.0;
                } catch (e) {
                  // Skip if can't parse dates
                }
              }
            }

            // Add to unique dates if has complete attendance
            if (hasCompleteAttendance) {
              uniqueDates.add(dateStr);
            }
          }
        } catch (e) {
          // Skip days with errors, continue to next day
          continue;
        }
      }

      return {
        'present_days': uniqueDates.length,
        'total_hours': totalHours,
      };
    } catch (e) {
      throw Exception('Error fetching month summary: $e');
    }
  }

  /// Mark attendance with location and photo
  Future<Map<String, dynamic>> markAttendance({
    required String type, // 'check_in' or 'check_out'
    required double latitude,
    required double longitude,
    String? photoBase64,
    File? photoFile,
  }) async {
    try {
      // The backend requires facial selfie verification and/or manual marking APIs.
      // For now, we signal unsupported until the selfie flow is integrated.
      throw Exception('Attendance marking requires selfie-based API integration.');
    } catch (e) {
      throw Exception('Error marking attendance: $e');
    }
  }

  /// Get attendance reports with filters
  Future<Map<String, dynamic>> getAttendanceReport({
    String? from,
    String? to,
    String? employeeId,
    String? departmentId,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (from != null) body['from'] = from;
      if (to != null) body['to'] = to;
      if (employeeId != null) body['employee_id'] = employeeId;
      if (departmentId != null) body['department_id'] = departmentId;

      final response = await http.post(
        Uri.parse(ApiConfig.attendanceReports()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to load attendance report: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching attendance report: $e');
    }
  }

  /// Get attendance entries by attendance ID
  Future<Map<String, dynamic>> getAttendanceEntries(String attendanceId) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.attendanceReportsDetails(attendanceId)),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to load attendance entries: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching attendance entries: $e');
    }
  }

  /// Download attendance report
  Future<void> downloadAttendanceReport({
    String? from,
    String? to,
    String? employeeId,
    String? departmentId,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (from != null) body['from'] = from;
      if (to != null) body['to'] = to;
      if (employeeId != null) body['employee_id'] = employeeId;
      if (departmentId != null) body['department_id'] = departmentId;

      final response = await http.post(
        Uri.parse(ApiConfig.attendanceDownload()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(body),
      );

      if (response.statusCode != 200) {
        throw Exception('Failed to download attendance report: ${response.statusCode}');
      }
      // Handle file download - you may want to save it to device storage
    } catch (e) {
      throw Exception('Error downloading attendance report: $e');
    }
  }

  /// Get visitor attendance list
  Future<List<Map<String, dynamic>>> getVisitorAttendanceList() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.attendanceVisitorList()),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) return List<Map<String, dynamic>>.from(data);
        if (data is Map && data['data'] != null) {
          return List<Map<String, dynamic>>.from(data['data']);
        }
        return [];
      }
      throw Exception('Failed to load visitor attendance: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching visitor attendance: $e');
    }
  }

  /// Get contract labour attendance list
  Future<List<Map<String, dynamic>>> getContractLabourAttendanceList() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.attendanceContractLabourList()),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) return List<Map<String, dynamic>>.from(data);
        if (data is Map && data['data'] != null) {
          return List<Map<String, dynamic>>.from(data['data']);
        }
        return [];
      }
      throw Exception('Failed to load contract labour attendance: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching contract labour attendance: $e');
    }
  }

  /// Handle API response
  Map<String, dynamic> _handleResponse(http.Response response) {
    if (response.statusCode == 200 || response.statusCode == 201) {
      try {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      } catch (e) {
        // If response is not JSON, return the raw body as error
        throw Exception('Invalid JSON response: ${response.body}');
      }
    } else {
      // Try to parse error message
      try {
        final errorData = jsonDecode(response.body);
        throw Exception(errorData['message'] ?? 'Failed to mark attendance: ${response.statusCode}');
      } catch (e) {
        // If error response is not JSON, show raw body
        throw Exception('Server error (${response.statusCode}): ${response.body}');
      }
    }
  }

  /// Convert image file to base64 string
  Future<String> imageToBase64(File imageFile) async {
    final bytes = await imageFile.readAsBytes();
    return base64Encode(bytes);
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
