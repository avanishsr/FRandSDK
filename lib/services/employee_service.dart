import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../config/api_config.dart';
import 'auth_headers.dart';
import 'auth_service.dart';
import '../main.dart';

class EmployeeService {
  /// Get list of all active employees with department and designation names
  Future<List<Map<String, dynamic>>> getEmployeeList() async {
    try {
      final role = await _getCurrentRole();
      final headers = await AuthHeaders.jsonHeaders();
      final response = await http.get(
        Uri.parse(ApiConfig.employeeList(role)),
        headers: headers,
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        } else if (data is Map && data['data'] != null) {
          return List<Map<String, dynamic>>.from(data['data']);
        }
        return [];
      } else if (response.statusCode == 401) {
        // Handle token expiration - logout and redirect to login
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        // Try to parse error message from response
        String errorMessage = 'Failed to load employee list: ${response.statusCode}';
        try {
          final errorData = jsonDecode(response.body);
          errorMessage = errorData['message'] ?? errorMessage;
        } catch (_) {}
        throw Exception(errorMessage);
      }
    } catch (e) {
      throw Exception('Error fetching employee list: $e');
    }
  }

  /// Get employee details by ID
  Future<Map<String, dynamic>> getEmployeeDetails(String employeeId) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.employeeDetails(employeeId)),
        headers: await AuthHeaders.jsonHeaders(),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        debugPrint('Employee details----------------------->: $data');
        if (data is Map<String, dynamic>) {
          return data;
        } else if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        throw Exception('Invalid response format');
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        throw Exception('Failed to load employee details: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching employee details: $e');
    }
  }

  /// Get departments list
  Future<List<Map<String, dynamic>>> getDepartments() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.employeeCreate(fetch: 'departments')),
        headers: await AuthHeaders.jsonHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['departments'] != null) {
          return List<Map<String, dynamic>>.from(data['departments']);
        }
        return [];
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        throw Exception('Failed to load departments: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching departments: $e');
    }
  }

  /// Get designations list
  Future<List<Map<String, dynamic>>> getDesignations() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.employeeCreate(fetch: 'designations')),
        headers: await AuthHeaders.jsonHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['designations'] != null) {
          return List<Map<String, dynamic>>.from(data['designations']);
        }
        return [];
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        throw Exception('Failed to load designations: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching designations: $e');
    }
  }

  /// Get locations list
  Future<List<Map<String, dynamic>>> getLocations() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.employeeCreate(fetch: 'locations')),
        headers: await AuthHeaders.jsonHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['locations'] != null) {
          return List<Map<String, dynamic>>.from(data['locations']);
        }
        return [];
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        throw Exception('Failed to load locations: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching locations: $e');
    }
  }

  /// Helper method to get department name by ID
  Future<String?> getDepartmentName(String departmentId) async {
    try {
      final departments = await getDepartments();
      final dept = departments.firstWhere(
        (d) => d['_id']?.toString() == departmentId.toString(),
        orElse: () => <String, dynamic>{},
      );
      return dept['department_name'] as String?;
    } catch (e) {
      return null;
    }
  }

  /// Helper method to get designation name by ID
  Future<String?> getDesignationName(String designationId) async {
    try {
      final designations = await getDesignations();
      final desig = designations.firstWhere(
        (d) => d['_id'] == designationId,
        orElse: () => <String, dynamic>{},
      );
      return desig['designation_name'] as String?;
    } catch (e) {
      return null;
    }
  }

  /// Helper method to get location name by ID
  Future<String?> getLocationName(String locationId) async {
    try {
      final locations = await getLocations();
      final loc = locations.firstWhere(
        (l) => l['_id'] == locationId,
        orElse: () => <String, dynamic>{},
      );
      return loc['loc_name'] as String?;
    } catch (e) {
      return null;
    }
  }

  /// Create employee
  Future<Map<String, dynamic>> createEmployee(Map<String, dynamic> employeeData, {String? photoPath}) async {
    try {
      if (photoPath != null) {
        // Use multipart for file upload
        final request = http.MultipartRequest(
          'POST',
          Uri.parse(ApiConfig.employeeCreate()),
        );
        final headers = await AuthHeaders.jsonHeaders();
        request.headers.addAll(headers);
        
        employeeData.forEach((key, value) {
          if (value != null) {
            request.fields[key] = value.toString();
          }
        });
        
        request.files.add(await http.MultipartFile.fromPath(
          'employee_photo',
          photoPath,
        ));
        
        final streamedResponse = await request.send();
        final response = await http.Response.fromStream(streamedResponse);
        
        if (response.statusCode == 200 || response.statusCode == 201) {
          final data = jsonDecode(response.body);
          if (data is Map && data['data'] != null) {
            return Map<String, dynamic>.from(data['data']);
          }
          return Map<String, dynamic>.from(data);
        }
        throw Exception('Failed to create employee: ${response.statusCode}');
      } else {
        // Use JSON
        final response = await http.post(
          Uri.parse(ApiConfig.employeeCreate()),
          headers: await AuthHeaders.jsonHeaders(),
          body: jsonEncode(employeeData),
        );
        if (response.statusCode == 200 || response.statusCode == 201) {
          final data = jsonDecode(response.body);
          if (data is Map && data['data'] != null) {
            return Map<String, dynamic>.from(data['data']);
          }
          return Map<String, dynamic>.from(data);
        }
        throw Exception('Failed to create employee: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error creating employee: $e');
    }
  }

  /// Update employee
  Future<Map<String, dynamic>> updateEmployee(String id, Map<String, dynamic> employeeData) async {
    try {
      final response = await http.put(
        Uri.parse(ApiConfig.employeeUpdate(id)),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(employeeData),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to update employee: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error updating employee: $e');
    }
  }

  /// Delete employee
  Future<void> deleteEmployee(String id) async {
    try {
      final response = await http.delete(
        Uri.parse(ApiConfig.employeeDelete(id)),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to delete employee: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error deleting employee: $e');
    }
  }

  /// Get employee profile
  Future<Map<String, dynamic>> getEmployeeProfile(String id) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.employeeProfile(id)),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to load employee profile: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching employee profile: $e');
    }
  }

  /// Update employee status
  Future<void> updateEmployeeStatus(Map<String, dynamic> statusData) async {
    try {
      final response = await http.patch(
        Uri.parse(ApiConfig.employeeUpdateStatus()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(statusData),
      );
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to update employee status: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error updating employee status: $e');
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

  /// Update employee profile photo
  Future<Map<String, dynamic>> updateEmployeeProfilePhoto(String employeeId, File photoFile) async {
    try {
      final request = http.MultipartRequest(
        'PUT',
        Uri.parse(ApiConfig.employeeProfileUpdate(employeeId)),
      );
      
      final headers = await AuthHeaders.jsonHeaders();
      headers.remove('Content-Type');
      request.headers.addAll(headers);
      
      request.files.add(await http.MultipartFile.fromPath(
        'employee_photo',
        photoFile.path,
      ));
      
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
      } else {
        String errorMessage = 'Failed to update profile photo: ${response.statusCode}';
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
      throw Exception('Error updating profile photo: $e');
    }
  }

  /// Upload a single selfie (front, left, or right) for employee
  Future<Map<String, dynamic>> uploadSingleSelfie({
    required String aadhaarNumber,
    required File photo,
    required String photoType, // 'front', 'left', or 'right'
  }) async {
    try {
      // Verify file exists before attempting upload
      if (!await photo.exists()) {
        throw Exception('$photoType photo file not found');
      }

      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.uploadSelfie()),
      );
      
      final headers = await AuthHeaders.jsonHeaders();
      headers.remove('Content-Type');
      request.headers.addAll(headers);
      
      request.fields['aadhaarNumber'] = aadhaarNumber;
      
      // The /upload-selfie route expects 'employee_photo' field name
      // We'll use the same field name for all three photos (front, left, right)
      // The backend will process them sequentially
      request.files.add(await http.MultipartFile.fromPath(
        'employee_photo',
        photo.path,
      ));
      
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      
      // Log response for debugging
      print('Upload $photoType selfie response status: ${response.statusCode}');
      print('Upload $photoType selfie response body: ${response.body}');
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        
        // Check if the response indicates actual success
        if (data is Map) {
          // Check for success field in response
          if (data['success'] == false) {
            final errorMsg = data['message'] ?? 
                           data['error'] ?? 
                           'Upload failed on server';
            throw Exception(errorMsg);
          }
          
          // Extract FRS ID from various possible locations in response
          String? frsId;
          frsId = data['frs_id']?.toString() ?? 
                  data['data']?['frs_id']?.toString() ??
                  data['employee_frs_id']?.toString() ??
                  data['data']?['employee_frs_id']?.toString();
          
          // Check for FRS ID to confirm FRS upload succeeded
          if (frsId == null || frsId.isEmpty) {
            // This might be okay if it's an update, but log it
            print('Warning: No FRS ID in response. FRS upload may have failed.');
          } else {
            print('FRS ID found in response: $frsId');
          }
          
          // Return data with FRS ID included if found
          if (data['data'] != null) {
            final result = Map<String, dynamic>.from(data['data']);
            if (frsId != null && frsId.isNotEmpty) {
              result['frs_id'] = frsId;
            }
            return result;
          }
          
          // If no nested data, return the whole response but ensure frs_id is at top level
          final result = Map<String, dynamic>.from(data);
          if (frsId != null && frsId.isNotEmpty && result['frs_id'] == null) {
            result['frs_id'] = frsId;
          }
          return result;
        }
        return Map<String, dynamic>.from(data);
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        String errorMessage = 'Failed to upload $photoType selfie: ${response.statusCode}';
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
      throw Exception('Error uploading $photoType selfie: $e');
    }
  }

  /// Upload three selfies (front, left, right) for employee
  /// Uses /employeeupload-selfies route to upload all photos together in a single request
  Future<Map<String, dynamic>> uploadEmployeeSelfies({
    required String aadhaarNumber,
    File? frontPhoto,
    File? leftPhoto,
    File? rightPhoto,
  }) async {
    if (frontPhoto == null && leftPhoto == null && rightPhoto == null) {
      throw Exception('At least one selfie (front, left, or right) is required');
    }

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.uploadEmployeeSelfies()),
      );
      
      final headers = await AuthHeaders.jsonHeaders();
      headers.remove('Content-Type');
      request.headers.addAll(headers);
      
      // Add aadhaar number to request fields
      request.fields['aadhaarNumber'] = aadhaarNumber;
      
      // Add photos with correct field names: front, left, right
      if (frontPhoto != null && await frontPhoto.exists()) {
        request.files.add(await http.MultipartFile.fromPath(
          'front',
          frontPhoto.path,
        ));
      }
      
      if (leftPhoto != null && await leftPhoto.exists()) {
        request.files.add(await http.MultipartFile.fromPath(
          'left',
          leftPhoto.path,
        ));
      }
      
      if (rightPhoto != null && await rightPhoto.exists()) {
        request.files.add(await http.MultipartFile.fromPath(
          'right',
          rightPhoto.path,
        ));
      }
      
      print('Uploading selfies to /employeeupload-selfies endpoint');
      print('Front photo: ${frontPhoto != null ? "provided" : "not provided"}');
      print('Left photo: ${leftPhoto != null ? "provided" : "not provided"}');
      print('Right photo: ${rightPhoto != null ? "provided" : "not provided"}');
      
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      
      // Log response for debugging
      print('Upload selfies response status: ${response.statusCode}');
      print('Upload selfies response body: ${response.body}');
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        
        // Check if the response indicates actual success
        if (data is Map) {
          // Check for success field in response
          if (data['success'] == false) {
            final errorMsg = data['message'] ?? 
                           data['error'] ?? 
                           'Upload failed on server';
            throw Exception(errorMsg);
          }
          
          // Return the response data with all fields
          return Map<String, dynamic>.from(data);
        }
        return Map<String, dynamic>.from(data);
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else if (response.statusCode == 400 || response.statusCode == 404 || response.statusCode == 409) {
        // Handle client errors (400, 404, 409) - these have meaningful error messages
        String errorMessage = 'Failed to upload selfies: ${response.statusCode}';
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
      } else {
        String errorMessage = 'Failed to upload selfies: ${response.statusCode}';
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
      throw Exception('Error uploading selfies: $e');
    }
  }

  /// Download employee ID card
  Future<String> downloadEmployeeIdCard(String employeeId, String employeeName) async {
    try {
      // Trim and clean the employee ID to avoid any whitespace issues
      final cleanEmployeeId = employeeId.trim();
      if (cleanEmployeeId.isEmpty) {
        throw Exception('Employee ID cannot be empty');
      }
      
      final url = ApiConfig.employeeGenerateIdCard(cleanEmployeeId);
      print('Downloading employee ID card from: $url');
      print('Employee ID used: $cleanEmployeeId');
      
      final response = await http.get(
        Uri.parse(url),
        headers: await AuthHeaders.jsonHeaders(),
      );

      if (response.statusCode == 200) {
        // Use app-specific directory (no direct /Download write)
        Directory baseDir;
        if (Platform.isAndroid) {
          baseDir = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
        } else {
          baseDir = await getApplicationDocumentsDirectory();
        }

        final downloadsDir = Directory('${baseDir.path}/FRSecure/Passes');
        if (!await downloadsDir.exists()) {
          await downloadsDir.create(recursive: true);
        }

        // Extract filename from Content-Disposition header (handles inline disposition)
        // Backend format: inline; filename={employee_id}_ID_Card.pdf
        String fileName;
        final contentDisposition = response.headers['content-disposition'];
        
        if (contentDisposition != null && contentDisposition.contains('filename=')) {
          // Extract filename from header (handles both inline and attachment)
          final filenamePattern = RegExp(r'filename[^;=\n]*=([^;\n]*)');
          final filenameMatch = filenamePattern.firstMatch(contentDisposition);
          if (filenameMatch != null) {
            String extractedName = filenameMatch.group(1) ?? '';
            // Remove quotes if present (both single and double)
            extractedName = extractedName.trim();
            if (extractedName.startsWith('"') && extractedName.endsWith('"')) {
              extractedName = extractedName.substring(1, extractedName.length - 1);
            } else if (extractedName.startsWith("'") && extractedName.endsWith("'")) {
              extractedName = extractedName.substring(1, extractedName.length - 1);
            }
            if (extractedName.isNotEmpty) {
              fileName = extractedName;
            } else {
              // Fallback: Use backend format {employee_id}_ID_Card.pdf
              fileName = '${cleanEmployeeId}_ID_Card.pdf';
            }
          } else {
            // Fallback: Use backend format {employee_id}_ID_Card.pdf
            fileName = '${cleanEmployeeId}_ID_Card.pdf';
          }
        } else {
          // No Content-Disposition header, use backend format
          fileName = '${cleanEmployeeId}_ID_Card.pdf';
        }

        // Ensure filename ends with .pdf
        if (!fileName.toLowerCase().endsWith('.pdf')) {
          fileName = '$fileName.pdf';
        }

        final filePath = '${downloadsDir.path}/$fileName';

        // Save the PDF file
        final file = File(filePath);
        await file.writeAsBytes(response.bodyBytes);

        print('ID card saved to: $filePath');
        print('Filename: $fileName');
        return filePath;
      } else if (response.statusCode == 401) {
        await _handleUnauthorized();
        throw Exception('Session expired. Please login again.');
      } else {
        final errorBody = response.body.isNotEmpty ? response.body : 'Unknown error';
        print('Error response status: ${response.statusCode}');
        print('Error response body: $errorBody');
        print('Request URL: $url');
        throw Exception('Failed to download employee ID card: ${response.statusCode} - $errorBody');
      }
    } catch (e) {
      if (e.toString().contains('Exception:')) {
        rethrow;
      }
      throw Exception('Error downloading employee ID card: $e');
    }
  }
}
