import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_headers.dart';

class ContractLabourService {
  Future<List<Map<String, dynamic>>> getContractLabours() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.contractLabourList()),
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
      throw Exception('Failed to load contract labours: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching contract labours: $e');
    }
  }

  Future<Map<String, dynamic>> getContractLabourById(String id) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.contractLabourDetails(id)),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map) return Map<String, dynamic>.from(data);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        throw Exception('Invalid response format');
      }
      throw Exception('Failed to load contract labour: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching contract labour: $e');
    }
  }

  Future<Map<String, dynamic>> createContractLabour({
    required Map<String, dynamic> labourData,
    File? labourPhoto,
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.contractLabourCreate()),
      );
      
      final headers = await AuthHeaders.jsonHeaders();
      request.headers.addAll(headers);
      
      labourData.forEach((key, value) {
        if (value != null) {
          request.fields[key] = value.toString();
        }
      });
      
      if (labourPhoto != null) {
        request.files.add(await http.MultipartFile.fromPath(
          'labour_photo',
          labourPhoto.path,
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
      }
      throw Exception('Failed to create contract labour: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error creating contract labour: $e');
    }
  }

  Future<Map<String, dynamic>> updateContractLabour({
    required String id,
    required Map<String, dynamic> labourData,
    File? aadhaarPhoto,
    File? labourPhoto,
  }) async {
    try {
      final request = http.MultipartRequest(
        'PUT',
        Uri.parse(ApiConfig.contractLabourUpdate(id)),
      );
      
      final headers = await AuthHeaders.jsonHeaders();
      request.headers.addAll(headers);
      
      labourData.forEach((key, value) {
        if (value != null) {
          request.fields[key] = value.toString();
        }
      });
      
      if (aadhaarPhoto != null) {
        request.files.add(await http.MultipartFile.fromPath(
          'labour_aadhaar_photo',
          aadhaarPhoto.path,
        ));
      }
      if (labourPhoto != null) {
        request.files.add(await http.MultipartFile.fromPath(
          'labour_photo',
          labourPhoto.path,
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
      }
      throw Exception('Failed to update contract labour: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error updating contract labour: $e');
    }
  }

  Future<void> deleteContractLabour(String id) async {
    try {
      final response = await http.delete(
        Uri.parse(ApiConfig.contractLabourDelete(id)),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to delete contract labour: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error deleting contract labour: $e');
    }
  }

  Future<void> bulkInsertContractLabour(File file) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(ApiConfig.contractLabourBulkInsert()),
      );
      
      final headers = await AuthHeaders.jsonHeaders();
      request.headers.addAll(headers);
      
      request.files.add(await http.MultipartFile.fromPath('file', file.path));
      
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception('Failed to bulk insert contract labour: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error bulk inserting contract labour: $e');
    }
  }

  Future<void> updateContractLabourStatus(Map<String, dynamic> statusData) async {
    try {
      final response = await http.patch(
        Uri.parse(ApiConfig.contractLabourUpdateStatus()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(statusData),
      );
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to update contract labour status: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error updating contract labour status: $e');
    }
  }

  Future<void> updateContractLabourActiveStatus(Map<String, dynamic> statusData) async {
    try {
      final response = await http.patch(
        Uri.parse(ApiConfig.contractLabourUpdateActiveStatus()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(statusData),
      );
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to update contract labour active status: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error updating contract labour active status: $e');
    }
  }
}

