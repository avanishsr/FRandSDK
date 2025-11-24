import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_headers.dart';

class AadhaarService {
  Future<Map<String, dynamic>> verifyAadhaar(String aadhaarNumber) async {
    try {
      final response = await http.post(
        Uri.parse(ApiConfig.verifyAadhaar()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode({'aadhaarNumber': aadhaarNumber}),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to verify Aadhaar: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error verifying Aadhaar: $e');
    }
  }

  Future<Map<String, dynamic>> verifyAadhaarOtp({
    required String aadhaarNumber,
    required String referenceId,
    required String otp,
  }) async {
    try {
      final response = await http.post(
        Uri.parse(ApiConfig.verifyAadhaarOtp()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode({
          'aadhaarNumber': aadhaarNumber,
          'reference_id': referenceId,
          'otp': otp,
        }),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to verify Aadhaar OTP: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error verifying Aadhaar OTP: $e');
    }
  }

  Future<Map<String, dynamic>> uploadSelfie({
    required String aadhaarNumber,
    required File selfieFile,
    String? fieldName, // 'employee_photo', 'visitor_photo', or 'labour_photo'
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.uploadSelfie()),
      );
      
      final headers = await AuthHeaders.jsonHeaders();
      request.headers.addAll(headers);
      
      request.fields['aadhaarNumber'] = aadhaarNumber;
      
      final field = fieldName ?? 'employee_photo';
      request.files.add(await http.MultipartFile.fromPath(
        field,
        selfieFile.path,
      ));
      
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to upload selfie: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error uploading selfie: $e');
    }
  }

  Future<Map<String, dynamic>> fetchAttendanceRecord({
    required File selfiePhoto,
    required String selfieClickedTimestamp,
    required String attendeeType, // 'employee', 'visitor', or 'labour'
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.fetchAttendanceRecord()),
      );
      
      final headers = await AuthHeaders.jsonHeaders();
      request.headers.addAll(headers);
      
      request.fields['selfie_clicked_timestamp'] = selfieClickedTimestamp;
      request.fields['attendeeType'] = attendeeType;
      
      request.files.add(await http.MultipartFile.fromPath(
        'selfie_photo',
        selfiePhoto.path,
      ));
      
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to fetch attendance record: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching attendance record: $e');
    }
  }

  Future<Map<String, dynamic>> markManualAttendance({
    required String subjectName,
    required String subjectFrsId,
    required String attendeeType,
    required String attendeeId,
    required String selfieClickedTimestamp,
    required String status, // 'auto' or 'manual'
    required String entryType, // 'in' or 'out'
  }) async {
    try {
      final requestBody = {
        'subject_name': subjectName,
        'subject_frs_id': subjectFrsId,
        'attendee_type': attendeeType,
        'attendee_id': attendeeId,
        'selfie_clicked_timestamp': selfieClickedTimestamp,
        'status': status,
        'entry_type': entryType,
      };

      final response = await http.post(
        Uri.parse(ApiConfig.markManualAttendance()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return Map<String, dynamic>.from(data);
      }

      // Try to parse error message from response
      String errorMessage = 'Failed to mark manual attendance: ${response.statusCode}';
      try {
        final errorData = jsonDecode(response.body);
        errorMessage = errorData['message'] ?? errorMessage;
      } catch (_) {
        errorMessage = 'Failed to mark manual attendance: ${response.statusCode} - ${response.body}';
      }
      
      throw Exception(errorMessage);
    } catch (e) {
      if (e.toString().contains('Exception:')) {
        rethrow;
      }
      throw Exception('Error marking manual attendance: $e');
    }
  }
}

