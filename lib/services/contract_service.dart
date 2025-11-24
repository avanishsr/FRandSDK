import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_headers.dart';

class ContractService {
  Future<List<Map<String, dynamic>>> getContracts() async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.contractList()),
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
      throw Exception('Failed to load contracts: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching contracts: $e');
    }
  }

  Future<Map<String, dynamic>> getContractById(String id) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.contractDetails(id)),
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
      throw Exception('Failed to load contract: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching contract: $e');
    }
  }

  Future<Map<String, dynamic>> getContractByGst(String gstNumber) async {
    try {
      final response = await http.get(
        Uri.parse(ApiConfig.contractByGst(gstNumber)),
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
      throw Exception('Failed to load contract: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error fetching contract by GST: $e');
    }
  }

  Future<Map<String, dynamic>> createContract(Map<String, dynamic> contractData) async {
    try {
      final response = await http.post(
        Uri.parse(ApiConfig.contractCreate()),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(contractData),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to create contract: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error creating contract: $e');
    }
  }

  Future<Map<String, dynamic>> updateContract(String id, Map<String, dynamic> contractData) async {
    try {
      final response = await http.put(
        Uri.parse(ApiConfig.contractUpdate(id)),
        headers: await AuthHeaders.jsonHeaders(),
        body: jsonEncode(contractData),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map && data['data'] != null) {
          return Map<String, dynamic>.from(data['data']);
        }
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Failed to update contract: ${response.statusCode}');
    } catch (e) {
      throw Exception('Error updating contract: $e');
    }
  }

  Future<void> deleteContract(String id) async {
    try {
      final response = await http.delete(
        Uri.parse(ApiConfig.contractDelete(id)),
        headers: await AuthHeaders.jsonHeaders(),
      );
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to delete contract: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error deleting contract: $e');
    }
  }
}

