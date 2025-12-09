import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../config/api_config.dart';
import 'auth_headers.dart';
import 'auth_service.dart';
import '../main.dart';

class DuplicateVisitorException implements Exception {
  final Map<String, dynamic> visitor;
  final String message;

  DuplicateVisitorException(this.message, this.visitor);

  @override
  String toString() => message;
}

class VisitorService {
  Future<List<Map<String, dynamic>>> getVisitors({String status = 'active'}) async {
    try {
      final role = await _getCurrentRole();
      final response = await http.get(
        Uri.parse(
          ApiConfig.visitorsList(
            role: role,
            status: status.isEmpty ? 'active' : status,
          ),
        ),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // Handle different response formats
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
        if (data is Map) {
          if (data['data'] != null && data['data'] is List) {
            return List<Map<String, dynamic>>.from(data['data']);
          }
          if (data['visitors'] != null && data['visitors'] is List) {
            return List<Map<String, dynamic>>.from(data['visitors']);
          }
        }
        return [];
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        String errorMessage = 'Failed to load visitors: ${response.statusCode}';
        try {
          final errorBody = jsonDecode(response.body);
          if (errorBody is Map && errorBody['message'] != null) {
            errorMessage = errorBody['message'].toString();
          } else if (errorBody is Map && errorBody['error'] != null) {
            errorMessage = errorBody['error'].toString();
          }
        } catch (_) {
          // Use default error message
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      if (e.toString().contains('Session expired')) {
        rethrow;
      }
      throw Exception('Error fetching visitors: $e');
    }
  }

  Future<Map<String, dynamic>> getVisitorById(String id) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.visitorsDetails(id)),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // Handle different response formats
        if (data is Map) {
          if (data['data'] != null) {
            return Map<String, dynamic>.from(data['data']);
          }
          // Direct visitor object
          return Map<String, dynamic>.from(data);
        }
        throw Exception('Invalid response format: expected Map, got ${data.runtimeType}');
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else if (response.statusCode == 404) {
        throw Exception('Visitor not found');
      } else {
        String errorMessage = 'Failed to load visitor: ${response.statusCode}';
        try {
          final errorBody = jsonDecode(response.body);
          if (errorBody is Map && errorBody['message'] != null) {
            errorMessage = errorBody['message'].toString();
          } else if (errorBody is Map && errorBody['error'] != null) {
            errorMessage = errorBody['error'].toString();
          }
        } catch (_) {
          // Use default error message
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      if (e.toString().contains('Session expired')) {
        rethrow;
      }
      throw Exception('Error fetching visitor: $e');
    }
  }

  Future<Map<String, dynamic>?> findVisitorByAadhaarOrPhone({
    String? aadhaar,
    String? phone,
    String status = 'all',
  }) async {
    final normalizedAadhaar = aadhaar?.replaceAll(RegExp(r'\s+'), '');
    final normalizedPhone = phone?.replaceAll(RegExp(r'\s+'), '');

    if ((normalizedAadhaar == null || normalizedAadhaar.isEmpty) &&
        (normalizedPhone == null || normalizedPhone.isEmpty)) {
      return null;
    }

    final statuses = status == 'all' ? ['active', 'inactive'] : [status];
    final seenIds = <String>{};

    for (final currentStatus in statuses) {
      List<Map<String, dynamic>> visitorsForStatus = [];
      try {
        visitorsForStatus = await getVisitors(status: currentStatus);
      } catch (e) {
        if (!e.toString().contains('404')) {
          rethrow;
        }
        continue;
      }

      for (final visitor in visitorsForStatus) {
        final visitorKey = visitor['_id']?.toString() ??
            visitor['visitor_id']?.toString() ??
            visitor.hashCode.toString();
        if (seenIds.contains(visitorKey)) continue;
        seenIds.add(visitorKey);

        final visitorAadhaar =
            (visitor['aadhaar_number'] ?? '').toString().replaceAll(RegExp(r'\s+'), '');
        final visitorPhone =
            (visitor['phone_no'] ?? '').toString().replaceAll(RegExp(r'\s+'), '');

        final matchesAadhaar = normalizedAadhaar != null &&
            normalizedAadhaar.isNotEmpty &&
            visitorAadhaar == normalizedAadhaar;
        final matchesPhone = normalizedPhone != null &&
            normalizedPhone.isNotEmpty &&
            visitorPhone == normalizedPhone;

        if (matchesAadhaar || matchesPhone) {
          return visitor;
        }
      }
    }

    return null;
  }

  Future<Map<String, dynamic>> createVisitorAppointment({
    required String appointmentId,
    required Map<String, dynamic> appointmentData,
    File? vehicleRcBook,
    File? driverDlPhoto,
  }) async {
    final filteredData = Map<String, dynamic>.from(appointmentData)
      ..removeWhere(
        (key, value) =>
            value == null ||
            (value is String && value.trim().isEmpty) ||
            (value is List && value.isEmpty),
      );

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.visitorsCreateAppointment(appointmentId)),
      );

      final headers = await AuthHeaders.jsonHeaders();
      headers.remove('Content-Type');
      request.headers.addAll(headers);

      filteredData.forEach((key, value) {
        if (value != null) {
          if (value is List || value is Map) {
            request.fields[key] = jsonEncode(value);
          } else {
            request.fields[key] = value.toString();
          }
        }
      });

      if (vehicleRcBook != null && await vehicleRcBook.exists()) {
        request.files.add(await http.MultipartFile.fromPath(
          'vehicle_rc_book',
          vehicleRcBook.path,
        ));
      }

      if (driverDlPhoto != null && await driverDlPhoto.exists()) {
        request.files.add(await http.MultipartFile.fromPath(
          'vehicle_driver_DL_photo',
          driverDlPhoto.path,
        ));
      }

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        if (data is Map<String, dynamic>) {
          return data;
        }
        if (data is Map) {
          return Map<String, dynamic>.from(data);
        }
        throw Exception('Unexpected response format: ${response.body}');
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        String errorMessage =
            'Failed to create appointment: ${response.statusCode}';
        try {
          final errorBody = jsonDecode(response.body);
          if (errorBody is Map) {
            errorMessage = errorBody['message'] ??
                errorBody['error'] ??
                errorBody['errors']?.toString() ??
                errorMessage;
          }
        } catch (_) {
          if (response.body.isNotEmpty) {
            errorMessage = '$errorMessage\n${response.body}';
          }
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      if (e.toString().contains('Session expired')) {
        rethrow;
      }
      throw Exception('Error creating appointment: $e');
    }
  }

  Future<Map<String, dynamic>> createVisitor({
    required Map<String, dynamic> visitorData,
    File? aadhaarPhoto,
    File? selfiePhoto,
    File? vehicleRcBook,
    File? driverDlPhoto,
  }) async {
    try {
      // Backend create route doesn't support file uploads (no multer)
      // Always send as JSON POST first
      final response = await http.post(
        Uri.parse(ApiConfig.visitorsCreate()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(visitorData),
      );
      
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        Map<String, dynamic> createdVisitor;
        
        // Backend returns: { message, visitor_group_id, visitors: [...], appointments: [...] }
        // Extract the first visitor from the visitors array
        if (data is Map && data['visitors'] != null && data['visitors'] is List) {
          final visitorsList = data['visitors'] as List;
          if (visitorsList.isNotEmpty) {
            createdVisitor = Map<String, dynamic>.from(visitorsList[0]);
          } else {
            throw Exception('No visitor returned in response');
          }
        } else if (data is Map && data['data'] != null) {
          createdVisitor = Map<String, dynamic>.from(data['data']);
        } else if (data is Map && data['visitor'] != null) {
          createdVisitor = Map<String, dynamic>.from(data['visitor']);
        } else if (data is Map && data['_id'] != null) {
          // Direct visitor object
          createdVisitor = Map<String, dynamic>.from(data);
        } else {
          throw Exception('Unexpected response format: ${response.body}');
        }
        
        // If files are provided, update visitor with files
        final hasFiles = (aadhaarPhoto != null && await aadhaarPhoto.exists()) ||
                         (selfiePhoto != null && await selfiePhoto.exists()) ||
                         (vehicleRcBook != null && await vehicleRcBook.exists()) ||
                         (driverDlPhoto != null && await driverDlPhoto.exists());
        
        if (hasFiles && createdVisitor['_id'] != null) {
          try {
            await updateVisitor(
              id: createdVisitor['_id'].toString(),
              visitorData: <String, dynamic>{}, // Empty data, just uploading files
              aadhaarPhoto: aadhaarPhoto,
              selfiePhoto: selfiePhoto,
              vehicleRcBook: vehicleRcBook,
              driverDlPhoto: driverDlPhoto,
            );
            // Refresh visitor data after file upload
            try {
              final updated = await getVisitorById(createdVisitor['_id'].toString());
              createdVisitor = updated;
            } catch (_) {
              // Ignore if refresh fails, use original data
            }
          } catch (e) {
            // Log but don't fail - visitor was created successfully
            print('Warning: Visitor created but files could not be uploaded: $e');
          }
        }
        
        return createdVisitor;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        String errorMessage = 'Failed to create visitor: ${response.statusCode}';
        Map<String, dynamic>? duplicateVisitor;
        try {
          final errorBody = jsonDecode(response.body);
          if (errorBody is Map) {
            if (errorBody['data'] is Map &&
                (errorBody['data'] as Map)['visitor'] is Map) {
              duplicateVisitor = Map<String, dynamic>.from(
                  (errorBody['data'] as Map)['visitor'] as Map);
            }
            errorMessage = errorBody['message'] ??
                errorBody['error'] ??
                errorBody['errors']?.toString() ??
                errorMessage;
          }
        } catch (_) {
          if (response.body.isNotEmpty) {
            errorMessage = '$errorMessage\n${response.body}';
          }
        }
        if (duplicateVisitor != null) {
          throw DuplicateVisitorException(errorMessage, duplicateVisitor);
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      if (e is DuplicateVisitorException) {
        rethrow;
      }
      if (e.toString().contains('Session expired')) {
        rethrow;
      }
      throw Exception('Error creating visitor: $e');
    }
  }

  Future<Map<String, dynamic>> updateVisitor({
    required String id,
    required Map<String, dynamic> visitorData,
    File? aadhaarPhoto,
    File? selfiePhoto,
    File? vehicleRcBook,
    File? driverDlPhoto,
  }) async {
    try {
      final request = http.MultipartRequest(
        'PUT',
        Uri.parse(ApiConfig.visitorsUpdate(id)),
      );
      
      final headers = await AuthHeaders.jsonHeaders();
      headers.remove('Content-Type');
      request.headers.addAll(headers);
      
      visitorData.forEach((key, value) {
        if (value != null) {
          // JSON stringify arrays/objects for multipart
          if (value is List || value is Map) {
            request.fields[key] = jsonEncode(value);
          } else {
            request.fields[key] = value.toString();
          }
        }
      });
      
      // Read file bytes directly instead of using fromPath to avoid path issues
      if (aadhaarPhoto != null && await aadhaarPhoto.exists()) {
        try {
          final bytes = await aadhaarPhoto.readAsBytes();
          final fileName = aadhaarPhoto.path.split(RegExp(r'[\\/]')).last;
          request.files.add(http.MultipartFile.fromBytes(
            'aadhar_Photo',
            bytes,
            filename: fileName,
          ));
        } catch (e) {
          print('Warning: Failed to read Aadhaar photo: $e');
        }
      }
      if (selfiePhoto != null && await selfiePhoto.exists()) {
        try {
          final bytes = await selfiePhoto.readAsBytes();
          final fileName = selfiePhoto.path.split(RegExp(r'[\\/]')).last;
          request.files.add(http.MultipartFile.fromBytes(
            'visitor_photo',
            bytes,
            filename: fileName,
          ));
        } catch (e) {
          print('Warning: Failed to read selfie photo: $e');
        }
      }
      if (vehicleRcBook != null && await vehicleRcBook.exists()) {
        try {
          final bytes = await vehicleRcBook.readAsBytes();
          final fileName = vehicleRcBook.path.split(RegExp(r'[\\/]')).last;
          request.files.add(http.MultipartFile.fromBytes(
            'vehicle_rc_book',
            bytes,
            filename: fileName,
          ));
        } catch (e) {
          print('Warning: Failed to read RC book: $e');
        }
      }
      if (driverDlPhoto != null && await driverDlPhoto.exists()) {
        try {
          final bytes = await driverDlPhoto.readAsBytes();
          final fileName = driverDlPhoto.path.split(RegExp(r'[\\/]')).last;
          request.files.add(http.MultipartFile.fromBytes(
            'vehicle_driver_DL_photo',
            bytes,
            filename: fileName,
          ));
        } catch (e) {
          print('Warning: Failed to read driver DL photo: $e');
        }
      }
      
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // Handle different response formats
        if (data is Map) {
          if (data['data'] != null) {
            return Map<String, dynamic>.from(data['data']);
          }
          if (data['visitor'] != null) {
            return Map<String, dynamic>.from(data['visitor']);
          }
          if (data['_id'] != null) {
            // Direct visitor object
            return Map<String, dynamic>.from(data);
          }
        }
        // Fallback to raw data
        return Map<String, dynamic>.from(data);
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        String errorMessage = 'Failed to update visitor: ${response.statusCode}';
        try {
          final errorBody = jsonDecode(response.body);
          if (errorBody is Map) {
            errorMessage = errorBody['message'] ??
                errorBody['error'] ??
                errorBody['errors']?.toString() ??
                errorMessage;
          }
        } catch (_) {
          if (response.body.isNotEmpty) {
            errorMessage = '$errorMessage\n${response.body}';
          }
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      if (e.toString().contains('Session expired')) {
        rethrow;
      }
      throw Exception('Error updating visitor: $e');
    }
  }

  Future<void> deleteVisitor(String id) async {
    try {
      final response = await http.delete(
        Uri.parse(ApiConfig.visitorsDelete(id)),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        return;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else if (response.statusCode == 404) {
        throw Exception('Appointment not found');
      } else {
        String errorMessage = 'Failed to delete appointment: ${response.statusCode}';
        try {
          final errorBody = jsonDecode(response.body);
          if (errorBody is Map && errorBody['message'] != null) {
            errorMessage = errorBody['message'].toString();
          } else if (errorBody is Map && errorBody['error'] != null) {
            errorMessage = errorBody['error'].toString();
          }
        } catch (_) {
          // Use default error message
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      if (e.toString().contains('Session expired')) {
        rethrow;
      }
      throw Exception('Error deleting appointment: $e');
    }
  }

  Future<void> updateVisitorStatus(Map<String, dynamic> statusData) async {
    try {
      // Backend expects visitorId in query params, not body
      final visitorId = statusData['visitorId'] ?? statusData['visitor_id'];
      if (visitorId == null) {
        throw Exception('visitorId is required');
      }
      
      // Remove visitorId from body and add to query params
      final bodyData = Map<String, dynamic>.from(statusData);
      bodyData.remove('visitorId');
      bodyData.remove('visitor_id');
      
      final uri = Uri.parse(ApiConfig.visitorsUpdateStatus()).replace(
        queryParameters: {'visitorId': visitorId.toString()},
      );
      
      final response = await http.patch(
        uri,
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(bodyData),
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        return;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        String errorMessage = 'Failed to update visitor status: ${response.statusCode}';
        try {
          final errorBody = jsonDecode(response.body);
          if (errorBody is Map && errorBody['message'] != null) {
            errorMessage = errorBody['message'].toString();
          } else if (errorBody is Map && errorBody['error'] != null) {
            errorMessage = errorBody['error'].toString();
          }
        } catch (_) {
          // Use default error message
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      if (e.toString().contains('Session expired')) {
        rethrow;
      }
      throw Exception('Error updating visitor status: $e');
    }
  }

  /// Approve visitor appointment
  Future<void> approveVisitor({
    required String visitorId,
    String? appointmentStatus,
    String? purposeOfVisit,
    String? startDate,
    String? expiryDate,
  }) async {
    try {
      final role = await _getCurrentRole();
      String status;
      
      // Determine approval status based on role
      if (role.toLowerCase() == 'super admin' || role.toLowerCase() == 'superadmin') {
        status = 'Approved';
      } else if (role.toLowerCase() == 'cisf') {
        status = 'Approved by CISF';
      } else {
        status = 'Approved by Host';
      }
      
      // Use provided status if available, otherwise use role-based status
      status = appointmentStatus ?? status;
      
      final statusData = <String, dynamic>{
        'visitorId': visitorId,
        'appointment_status': status,
      };
      
      if (purposeOfVisit != null) {
        statusData['purpose_of_visit'] = purposeOfVisit;
      }
      if (startDate != null) {
        statusData['start_date'] = startDate;
      }
      if (expiryDate != null) {
        statusData['expiry_date'] = expiryDate;
      }
      
      await updateVisitorStatus(statusData);
    } catch (e) {
      throw Exception('Error approving visitor: $e');
    }
  }

  /// Reject visitor appointment
  Future<void> rejectVisitor({
    required String visitorId,
    String? appointmentStatus,
    String? purposeOfVisit,
    String? startDate,
    String? expiryDate,
  }) async {
    try {
      final role = await _getCurrentRole();
      String status;
      
      // Determine rejection status based on role
      if (role.toLowerCase() == 'super admin' || role.toLowerCase() == 'superadmin') {
        status = 'Rejected';
      } else if (role.toLowerCase() == 'cisf') {
        status = 'Approval Rejected by CISF';
      } else {
        status = 'Approval Rejected by Host';
      }
      
      // Use provided status if available, otherwise use role-based status
      status = appointmentStatus ?? status;
      
      final statusData = <String, dynamic>{
        'visitorId': visitorId,
        'appointment_status': status,
      };
      
      if (purposeOfVisit != null) {
        statusData['purpose_of_visit'] = purposeOfVisit;
      }
      if (startDate != null) {
        statusData['start_date'] = startDate;
      }
      if (expiryDate != null) {
        statusData['expiry_date'] = expiryDate;
      }
      
      await updateVisitorStatus(statusData);
    } catch (e) {
      throw Exception('Error rejecting visitor: $e');
    }
  }

  /// Expose current role info so UI can adjust available actions.
  Future<String> getCurrentRole() => _getCurrentRole();

  static Future<void> _handleUnauthorized() async {
    final authService = AuthService();
    await authService.logout();
    
    if (navigatorKey.currentContext != null) {
      Navigator.of(navigatorKey.currentContext!).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
    }
  }

  Future<String> _getCurrentRole() async {
    final authService = AuthService();
    final storedRole = await authService.getSelectedRole();
    if (storedRole != null && storedRole.isNotEmpty) {
      return storedRole;
    }
    final userData = await authService.getUserData();

    if (userData != null) {
      final roles = userData['roles'];
      if (roles is List && roles.isNotEmpty) {
        final primaryRole = roles.first.toString();
        if (primaryRole.isNotEmpty) return primaryRole;
      }
      final userType = userData['userType'];
      if (userType is String && userType.isNotEmpty) {
        if (userType.length == 1) {
          return userType.toUpperCase();
        }
        return userType[0].toUpperCase() + userType.substring(1);
      }
    }

    return 'Employee';
  }

  Future<String> downloadVisitorPass(String visitorId, String visitorName, {String? hostName, String? appointmentDate}) async {
    try {
      // Visitor pass endpoint requires POST with body data
      final response = await http.post(
        Uri.parse(ApiConfig.visitorsGeneratePass(visitorId)),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode({
          if (hostName != null) 'hostName': hostName,
          if (appointmentDate != null) 'appointMentDate': appointmentDate,
        }),
      );

      if (response.statusCode == 200) {
        Directory downloadsDir;
        
        if (Platform.isAndroid) {
          // For Android, save to public Downloads folder
          final externalDir = await getExternalStorageDirectory();
          if (externalDir != null) {
            // Navigate to the public Downloads folder
            // Path structure: /storage/emulated/0/Download
            final parts = externalDir.path.split('/');
            final rootIndex = parts.indexWhere((part) => part == 'Android');
            if (rootIndex > 0) {
              final rootPath = parts.sublist(0, rootIndex).join('/');
              downloadsDir = Directory('$rootPath/Download');
            } else {
              // Fallback: try common Android Downloads path
              downloadsDir = Directory('/storage/emulated/0/Download');
            }
          } else {
            // Ultimate fallback
            downloadsDir = Directory('/storage/emulated/0/Download');
          }
          
          // Create directory if it doesn't exist
          if (!await downloadsDir.exists()) {
            await downloadsDir.create(recursive: true);
          }
        } else if (Platform.isIOS) {
          // For iOS, save to app's documents (accessible via Files app)
          final dir = await getApplicationDocumentsDirectory();
          downloadsDir = Directory('${dir.path}/Downloads');
          if (!await downloadsDir.exists()) {
            await downloadsDir.create(recursive: true);
          }
        } else {
          // Windows/Desktop: Use app documents
          final dir = await getApplicationDocumentsDirectory();
          downloadsDir = Directory('${dir.path}/Downloads');
          if (!await downloadsDir.exists()) {
            await downloadsDir.create(recursive: true);
          }
        }

        // Create a safe filename
        final safeVisitorName = visitorName.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
        final fileName = '${safeVisitorName}_visitor_pass.pdf';
        final filePath = '${downloadsDir.path}/$fileName';

        // Save the PDF file
        final file = File(filePath);
        await file.writeAsBytes(response.bodyBytes);

        return filePath;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        throw Exception('Failed to download visitor pass: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error downloading visitor pass: $e');
    }
  }
}

