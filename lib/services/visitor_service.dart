import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_headers.dart';
import 'auth_service.dart';
import '../main.dart';

class VisitorService {
  Future<List<Map<String, dynamic>>> getVisitors() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.visitorsList()),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) return List<Map<String, dynamic>>.from(data);
        if (data is Map && data['data'] != null) {
          return List<Map<String, dynamic>>.from(data['data']);
        }
        return [];
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }
      throw Exception('Failed to load visitors: ${response.statusCode}');
    } catch (e) {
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
        if (data is Map) return Map<String, dynamic>.from(data);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        throw Exception('Invalid response format');
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }
      throw Exception('Failed to load visitor: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching visitor: $e');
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
        
        if (data is Map && data['data'] != null) {
          createdVisitor = Map<String, dynamic>.from(data['data']);
        } else if (data is Map && data['visitor'] != null) {
          createdVisitor = Map<String, dynamic>.from(data['visitor']);
        } else {
          createdVisitor = Map<String, dynamic>.from(data);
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
        final bytes = await aadhaarPhoto.readAsBytes();
        final fileName = aadhaarPhoto.path.split(RegExp(r'[\\/]')).last;
        request.files.add(http.MultipartFile.fromBytes(
          'aadhar_Photo',
          bytes,
          filename: fileName,
        ));
      }
      if (selfiePhoto != null && await selfiePhoto.exists()) {
        final bytes = await selfiePhoto.readAsBytes();
        final fileName = selfiePhoto.path.split(RegExp(r'[\\/]')).last;
        request.files.add(http.MultipartFile.fromBytes(
          'visitor_photo',
          bytes,
          filename: fileName,
        ));
      }
      if (vehicleRcBook != null && await vehicleRcBook.exists()) {
        final bytes = await vehicleRcBook.readAsBytes();
        final fileName = vehicleRcBook.path.split(RegExp(r'[\\/]')).last;
        request.files.add(http.MultipartFile.fromBytes(
          'vehicle_rc_book',
          bytes,
          filename: fileName,
        ));
      }
      if (driverDlPhoto != null && await driverDlPhoto.exists()) {
        final bytes = await driverDlPhoto.readAsBytes();
        final fileName = driverDlPhoto.path.split(RegExp(r'[\\/]')).last;
        request.files.add(http.MultipartFile.fromBytes(
          'vehicle_driver_DL_photo',
          bytes,
          filename: fileName,
        ));
      }
      
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }
      throw Exception('Failed to update visitor: ${response.statusCode}');
    } catch (e) {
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
      }
      throw Exception('Failed to delete visitor: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error deleting visitor: $e');
    }
  }

  Future<void> updateVisitorStatus(Map<String, dynamic> statusData) async {
    try {
      final response = await http.patch(
        Uri.parse(ApiConfig.visitorsUpdateStatus()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(statusData),
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        return;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }
      throw Exception('Failed to update visitor status: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error updating visitor status: $e');
    }
  }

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
}

