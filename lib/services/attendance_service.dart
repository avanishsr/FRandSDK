import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_headers.dart';
import 'auth_service.dart';
import '../main.dart';
import '../utils/date_utils.dart' as DateUtil;
import '../utils/api_response_parser.dart';
import 'package:intl/intl.dart';

class AttendanceService {
  /// Get attendance records by date range and group by date
  /// Returns a map where keys are DateTime (normalized to start of day) and values are lists of attendance records
  /// All times are converted from UTC to IST for display
  Future<Map<DateTime, List<Map<String, dynamic>>>> getAttendanceByDateRange({
    required DateTime start,
    required DateTime end,
  }) async {
    try {
      final startDateStr = DateFormat('yyyy-MM-dd').format(start);
      final endDateStr = DateFormat('yyyy-MM-dd').format(end);
      
      debugPrint('=== Flutter: getAttendanceByDateRange ===');
      debugPrint('Date range: $startDateStr to $endDateStr');
      debugPrint('API URL: ${ApiConfig.mobileAttendanceList(startDate: startDateStr, endDate: endDateStr)}');
      
      final headers = await AuthHeaders.jsonHeaders();
      final response = await http.get(
        Uri.parse(ApiConfig.mobileAttendanceList(startDate: startDateStr, endDate: endDateStr)),
        headers: headers,
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final attendanceList = ApiResponseParser.parseAttendanceList(data);

        debugPrint('Raw API response status: ${response.statusCode}');
        debugPrint('Total records received: ${attendanceList.length}');
        
        if (attendanceList.isNotEmpty) {
          debugPrint('\n--- Sample Records (first 5) ---');
          for (int i = 0; i < (attendanceList.length > 5 ? 5 : attendanceList.length); i++) {
            final record = attendanceList[i];
            debugPrint('Record ${i + 1}:');
            debugPrint('  - date: ${record['date']}');
            debugPrint('  - in_time: ${record['in_time']}');
            debugPrint('  - out_time: ${record['out_time']}');
            debugPrint('  - attendee_id: ${record['attendee_id']}');
            debugPrint('  - subject_name: ${record['subject_name']}');
          }
        } else {
          debugPrint('No records found in API response');
        }

        // Group records by date (converted to IST)
        final events = <DateTime, List<Map<String, dynamic>>>{};

        for (var record in attendanceList) {
          try {
            // Parse date and convert to IST
            final dateValue = record['date'];
            final inTimeValue = record['in_time'];
            
            DateTime? recordDate;
            if (inTimeValue != null) {
              final inTimeUtc = DateTime.parse(inTimeValue.toString());
              recordDate = DateUtil.DateUtils.parseAttendanceDate(dateValue, fallbackFromInTime: inTimeUtc);
            } else {
              recordDate = DateUtil.DateUtils.parseAttendanceDate(dateValue);
            }

            if (recordDate == null) continue;

            // Get date key (normalized to start of day in IST)
            final dayKey = DateUtil.DateUtils.getDateKey(recordDate);

            if (!events.containsKey(dayKey)) {
              events[dayKey] = [];
            }

            // Store record with original UTC times (will be converted to IST on display)
            events[dayKey]!.add({
              'in_time': record['in_time'], // UTC from DB
              'out_time': record['out_time'], // UTC from DB
              'date': record['date'],
              'subject_name': record['subject_name'],
              'attendee_type': record['attendee_type'] ?? 'employee',
            });
          } catch (e) {
            // Skip records with invalid dates
            continue;
          }
        }

        debugPrint('\n--- Grouped Events Summary ---');
        debugPrint('Total unique days: ${events.length}');
        for (var entry in events.entries) {
          debugPrint('  ${DateFormat('yyyy-MM-dd').format(entry.key)}: ${entry.value.length} record(s)');
        }
        debugPrint('=== End getAttendanceByDateRange ===\n');

        return events;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        throw Exception(ApiResponseParser.extractErrorMessage(response.body, response.statusCode));
      }
    } catch (e) {
      if (e.toString().contains('Session expired')) {
        rethrow;
      }
      throw Exception('Error fetching attendance: $e');
    }
  }

  /// Get today's attendance status
  /// Returns times in IST (converted from UTC)
  Future<Map<String, dynamic>> getTodayAttendance({String? employeeId}) async {
    try {
      final today = DateTime.now();
      final date = '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      final response = await http.get(
        Uri.parse(ApiConfig.mobileAttendanceList(date: date)),
        headers: await AuthHeaders.jsonHeaders(),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final attendanceList = ApiResponseParser.parseAttendanceList(data);

        // Filter by employee_id if provided (though backend already filters)
        List<Map<String, dynamic>> filteredList = attendanceList;
        if (employeeId != null && employeeId.isNotEmpty) {
          filteredList = attendanceList.where((record) {
            final recordEmployeeId = record['attendee_id']?.toString() ?? 
                                   record['employee_id']?.toString() ?? '';
            return recordEmployeeId == employeeId.toString();
          }).toList();
        }

        // Find the most recent record
        DateTime? inTimeIst;
        DateTime? outTimeIst;

        if (filteredList.isNotEmpty) {
          // Sort by in_time descending to get the latest check-in
          filteredList.sort((a, b) {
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

          final latestRecord = filteredList.first;
          final inVal = latestRecord['in_time'];
          final outVal = latestRecord['out_time'];
          
          // Check if we have attendance (don't convert yet - UI will handle conversion)
          if (inVal != null) {
            inTimeIst = DateUtil.DateUtils.parseUtcToIst(inVal.toString());
          }
          if (outVal != null) {
            outTimeIst = DateUtil.DateUtils.parseUtcToIst(outVal.toString());
          }

          // Return original UTC time strings - UI will convert to IST for display
          return {
            'has_attendance': inTimeIst != null || outTimeIst != null,
            'check_in_time': inVal?.toString(), // UTC from DB
            'check_out_time': outVal?.toString(), // UTC from DB
          };
        }

        // No attendance found
        return {
          'has_attendance': false,
          'check_in_time': null,
          'check_out_time': null,
        };
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        throw Exception(ApiResponseParser.extractErrorMessage(response.body, response.statusCode));
      }
    } catch (e) {
      if (e.toString().contains('Session expired')) {
        rethrow;
      }
      throw Exception('Error fetching today\'s attendance: $e');
    }
  }

  /// Get monthly attendance + summary for a specific employee (using ReportsController)
  /// - `employeeMongoId` should be the Employee MongoDB `_id` (user_reference_id)
  /// - `month` can be any date in the desired month
  ///
  /// Response shape (normalized):
  /// {
  ///   'employee_id': String,
  ///   'employee_name': String,
  ///   'cpf_gpf_no_id': String,
  ///   'attendance': [
  ///     {
  ///       'formatted_date': 'YYYY-MM-DD',
  ///       'formatted_first_in_time': 'HH:MM:SS' | null,
  ///       'formatted_last_out_time': 'HH:MM:SS' | null,
  ///       'duration_in_hours': double | null,
  ///       'attendance_status': 'P' | 'A' | 'H'
  ///     },
  ///     ...
  ///   ],
  ///   'total_hours_in_month': double,
  ///   'total_working_days': int,
  /// }
  Future<Map<String, dynamic>> getEmployeeMonthlyAttendanceFromReports({
    required String employeeMongoId,
    required DateTime month,
  }) async {
    try {
      final firstOfMonth = DateTime(month.year, month.month, 1);
      final dateStr = DateFormat('yyyy-MM-dd').format(firstOfMonth);

      final body = {
        'date': dateStr,
        'id': employeeMongoId,
      };

      debugPrint('=== Flutter: getEmployeeMonthlyAttendanceFromReports ===');
      debugPrint('Request date: $dateStr, employeeMongoId: $employeeMongoId');
      debugPrint('API URL: ${ApiConfig.employeeAttendanceForMobileApp()}');

      final response = await http
          .post(
            Uri.parse(ApiConfig.employeeAttendanceForMobileApp()),
            headers: await AuthHeaders.jsonHeaders(),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['data'] is List) {
          final list = decoded['data'] as List;
          if (list.isNotEmpty && list.first is Map) {
            final result = Map<String, dynamic>.from(list.first as Map);
            debugPrint(
                'Reports API: days=${(result['attendance'] as List?)?.length ?? 0}, total_hours=${result['total_hours_in_month']}, total_working_days=${result['total_working_days']}');
            return result;
          }
        }
        debugPrint('Reports API returned no data for this employee/month');
        return <String, dynamic>{};
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        throw Exception(
            'Failed to fetch monthly attendance from reports: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching monthly attendance from reports: $e');
    }
  }

  /// Get monthly attendance summary
  /// Calculates directly from attendance records to avoid join issues
  /// Note: Backend filters by logged-in user's employee_id automatically
  /// Times are converted from UTC to IST for calculations
  Future<Map<String, dynamic>> getMonthSummary([String? month, String? employeeId]) async {
    try {
      // Build month range
      DateTime now = DateTime.now();
      if (month != null && month.length >= 7) {
        final parts = month.split('-');
        final y = int.tryParse(parts[0]) ?? now.year;
        final m = int.tryParse(parts[1]) ?? now.month;
        now = DateTime(y, m, 1);
      }
      final monthRange = DateUtil.DateUtils.getMonthRange(now);
      final start = monthRange['start']!;
      final end = monthRange['end']!;

      debugPrint('=== Flutter: getMonthSummary ===');
      debugPrint('Month: ${month ?? "current"}');
      debugPrint('Date range: ${DateFormat('yyyy-MM-dd').format(start)} to ${DateFormat('yyyy-MM-dd').format(end)}');

      // Use the new method to get attendance by date range
      final events = await getAttendanceByDateRange(start: start, end: end);

      // Calculate summary from grouped events
      final Set<String> uniqueDates = {};
      double totalHours = 0.0;
      int recordsProcessed = 0;
      int recordsWithBothTimes = 0;
      int recordsSkipped = 0;

      debugPrint('\n--- Calculating Total Hours ---');
      
      for (var entry in events.entries) {
        final dayKey = entry.key;
        final records = entry.value;
        final dateKey = '${dayKey.year.toString().padLeft(4, '0')}-${dayKey.month.toString().padLeft(2, '0')}-${dayKey.day.toString().padLeft(2, '0')}';

        debugPrint('\nProcessing date: $dateKey (${records.length} record(s))');

        // Check if any record has both in and out time
        bool hasCompleteAttendance = false;
        double dayTotalHours = 0.0;
        
        for (var record in records) {
          recordsProcessed++;
          final inTime = record['in_time'];
          final outTime = record['out_time'];

          if (inTime != null && outTime != null) {
            recordsWithBothTimes++;
            hasCompleteAttendance = true;

            // Calculate hours (convert UTC to IST first)
            try {
              final inTimeUtc = DateTime.parse(inTime.toString());
              final outTimeUtc = DateTime.parse(outTime.toString());
              
              // Convert to IST for calculation
              final inTimeIst = DateUtil.DateUtils.utcToIst(inTimeUtc);
              final outTimeIst = DateUtil.DateUtils.utcToIst(outTimeUtc);
              
              final hours = DateUtil.DateUtils.calculateHours(inTimeIst, outTimeIst);
              dayTotalHours += hours;
              totalHours += hours;
              
              debugPrint('  Record: in_time=$inTime (UTC) -> ${DateFormat('yyyy-MM-dd HH:mm:ss').format(inTimeIst)} (IST)');
              debugPrint('          out_time=$outTime (UTC) -> ${DateFormat('yyyy-MM-dd HH:mm:ss').format(outTimeIst)} (IST)');
              debugPrint('          Hours: ${hours.toStringAsFixed(2)}');
            } catch (e) {
              recordsSkipped++;
              debugPrint('  ERROR parsing record: $e');
            }
          } else {
            debugPrint('  Record skipped: missing ${inTime == null ? "in_time" : "out_time"}');
          }
        }

        if (hasCompleteAttendance) {
          uniqueDates.add(dateKey);
          debugPrint('  Day total: ${dayTotalHours.toStringAsFixed(2)} hours');
        } else {
          debugPrint('  Day skipped: no complete attendance');
        }
      }

      debugPrint('\n--- Summary Statistics ---');
      debugPrint('Total records processed: $recordsProcessed');
      debugPrint('Records with both in_time and out_time: $recordsWithBothTimes');
      debugPrint('Records skipped (parsing errors): $recordsSkipped');
      debugPrint('Present days: ${uniqueDates.length}');
      debugPrint('Total hours calculated: ${totalHours.toStringAsFixed(2)}');
      debugPrint('=== End getMonthSummary ===\n');

      return {
        'present_days': uniqueDates.length,
        'total_hours': totalHours,
      };
    } catch (e) {
      if (e.toString().contains('Session expired')) {
        rethrow;
      }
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
        return ApiResponseParser.parseAttendanceList(data);
      }
      throw Exception(ApiResponseParser.extractErrorMessage(response.body, response.statusCode));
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
        return ApiResponseParser.parseAttendanceList(data);
      }
      throw Exception(ApiResponseParser.extractErrorMessage(response.body, response.statusCode));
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
