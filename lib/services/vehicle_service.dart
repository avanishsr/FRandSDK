import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../config/api_config.dart';
import 'auth_headers.dart';
import 'auth_service.dart';
import '../main.dart';

class VehicleService {
  Future<List<Map<String, dynamic>>> getVehicles() async {
    try {
      final role = await _getCurrentRole();
      final response = await http.get(
        Uri.parse(ApiConfig.vehicleList(role)),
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
      throw Exception('Failed to load vehicles: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching vehicles: $e');
    }
  }

  Future<Map<String, dynamic>> getVehicleById(String id) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.vehicleDetails(id)),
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
      throw Exception('Failed to load vehicle: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching vehicle: $e');
    }
  }

  Future<Map<String, dynamic>> fetchRcDetails(Map<String, dynamic> rcData) async {
    try {
      final response = await http.post(
        Uri.parse(ApiConfig.vehicleFetchRc()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(rcData),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return Map<String, dynamic>.from(data);
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }
      throw Exception('Failed to fetch RC details: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching RC details: $e');
    }
  }

  Future<Map<String, dynamic>> createVehicle({
    required Map<String, dynamic> vehicleData,
    File? rcFile,
    File? dlFile,
    File? additionalDlFile,
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.vehicleCreate()),
      );
      
      final headers = await AuthHeaders.jsonHeaders();
      headers.remove('Content-Type');
      request.headers.addAll(headers);
      
      vehicleData.forEach((key, value) {
        if (value != null) {
          request.fields[key] = value.toString();
        }
      });
      
      if (rcFile != null) {
        request.files.add(await http.MultipartFile.fromPath(
          'vehicle_rc_book',
          rcFile.path,
        ));
      }
      if (dlFile != null) {
        request.files.add(await http.MultipartFile.fromPath(
          'vehicle_driver_DL_photo',
          dlFile.path,
        ));
      }
      if (additionalDlFile != null) {
        request.files.add(await http.MultipartFile.fromPath(
          'additional_dl',
          additionalDlFile.path,
        ));
      }
      
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        // Surface backend error details for easier troubleshooting
        String errorMessage = 'Failed to create vehicle: ${response.statusCode}';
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
      throw Exception('Error creating vehicle: $e');
    }
  }

  Future<Map<String, dynamic>> updateVehicle(String id, Map<String, dynamic> vehicleData) async {
    try {
      final response = await http.put(
        Uri.parse(ApiConfig.vehicleUpdate(id)),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(vehicleData),
      );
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
      throw Exception('Failed to update vehicle: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error updating vehicle: $e');
    }
  }

  Future<void> deleteVehicle(String id) async {
    try {
      final response = await http.delete(
        Uri.parse(ApiConfig.vehicleDelete(id)),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        return;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }
      throw Exception('Failed to delete vehicle: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error deleting vehicle: $e');
    }
  }

  Future<void> updateVehicleStatus(Map<String, dynamic> statusData) async {
    try {
      final response = await http.patch(
        Uri.parse(ApiConfig.vehicleUpdateStatus()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(statusData),
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        return;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }
      throw Exception('Failed to update vehicle status: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error updating vehicle status: $e');
    }
  }

  Future<void> updateVehicleActiveStatus(Map<String, dynamic> statusData) async {
    try {
      final response = await http.patch(
        Uri.parse(ApiConfig.vehicleUpdateActiveStatus()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(statusData),
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        return;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      }
      throw Exception('Failed to update vehicle active status: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error updating vehicle active status: $e');
    }
  }

  Future<String> downloadVehiclePass(String vehicleId, String vehicleNumber) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.vehicleGeneratePass(vehicleId)),
        headers: await AuthHeaders.jsonHeaders(),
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
        final safeVehicleNumber = vehicleNumber.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
        final fileName = '${safeVehicleNumber}_vehicle_pass.pdf';
        final filePath = '${downloadsDir.path}/$fileName';

        // Save the PDF file
        final file = File(filePath);
        await file.writeAsBytes(response.bodyBytes);

        return filePath;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        throw Exception('Failed to download vehicle pass: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error downloading vehicle pass: $e');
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

  Future<String> _getCurrentRole() async {
    final authService = AuthService();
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
}

