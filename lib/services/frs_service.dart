import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';

class FrsService {
  static String? _authToken;
  static String? _cookies;
  
  // FRS Base URL - should be configured in environment or ApiConfig
  static String get frsBaseUrl => ApiConfig.frsBaseUrl;
  
  /// Login to FRS and get authentication token
  Future<String> loginFRS() async {
    try {
      final loginUrl = '$frsBaseUrl/login';
      final credentials = ApiConfig.frsLoginCredentials;
      
      print('Attempting FRS login to: $loginUrl');
      
      final response = await http.post(
        Uri.parse(loginUrl),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode(credentials),
      ).timeout(const Duration(seconds: 30)); // Increased timeout
      
      print('FRS login response status: ${response.statusCode}');
      
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);
        _authToken = data['token'] ?? data['authToken'];
        _cookies = response.headers['set-cookie'];
        
        if (_authToken == null) {
          throw Exception('FRS login failed: No token in response. Response: ${response.body}');
        }
        
        print('FRS login successful, token obtained');
        return _authToken!;
      } else {
        throw Exception('FRS login failed: ${response.statusCode}. Response: ${response.body}');
      }
    } catch (e) {
      if (e.toString().contains('TimeoutException')) {
        throw Exception('FRS login timeout: Unable to connect to FRS server at $frsBaseUrl. Please check the FRS base URL and network connection.');
      }
      throw Exception('Error logging into FRS: $e');
    }
  }
  
  /// Extract face features from an image
  Future<Map<String, dynamic>> extractFaceFeatures(File imageFile, String fileName) async {
    try {
      // Ensure we're logged in
      if (_authToken == null) {
        await loginFRS();
      }
      
      final extractUrl = '$frsBaseUrl/external-functions/extract-faces-from-image';
      print('Extracting face features from: $fileName');
      
      final request = http.MultipartRequest('POST', Uri.parse(extractUrl));
      
      // Add authorization header
      request.headers['Authorization'] = 'Bearer $_authToken';
      if (_cookies != null) {
        request.headers['Cookie'] = _cookies!;
      }
      
      // Add file
      request.files.add(await http.MultipartFile.fromPath(
        'file',
        imageFile.path,
        filename: fileName,
      ));
      
      final streamedResponse = await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamedResponse);
      
      print('Face extraction response status: ${response.statusCode}');
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['items'] != null && (data['items'] as List).isNotEmpty) {
          print('Face features extracted successfully');
          return data['items'][0] as Map<String, dynamic>;
        } else {
          throw Exception('No face detected in image');
        }
      } else if (response.statusCode == 401) {
        // Token expired, try to login again
        print('FRS token expired, re-authenticating...');
        await loginFRS();
        return extractFaceFeatures(imageFile, fileName);
      } else {
        throw Exception('Face extraction failed: ${response.statusCode}. Response: ${response.body}');
      }
    } catch (e) {
      if (e.toString().contains('TimeoutException')) {
        throw Exception('Face extraction timeout: Unable to connect to FRS server. Please check network connection.');
      }
      throw Exception('Error extracting face features: $e');
    }
  }
  
  /// Get existing FRS subject by ID
  Future<Map<String, dynamic>> getSubject(String subjectId) async {
    try {
      if (_authToken == null) {
        await loginFRS();
      }
      
      final subjectUrl = '$frsBaseUrl/subjects/$subjectId';
      
      final response = await http.get(
        Uri.parse(subjectUrl),
        headers: {
          'Authorization': 'Bearer $_authToken',
          if (_cookies != null) 'Cookie': _cookies!,
        },
      ).timeout(const Duration(seconds: 10));
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else if (response.statusCode == 401) {
        await loginFRS();
        return getSubject(subjectId);
      } else {
        throw Exception('Failed to get subject: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error getting subject: $e');
    }
  }
  
  /// Update FRS subject by adding new images (PATCH)
  Future<Map<String, dynamic>> updateSubjectImages({
    required String subjectId,
    required Map<String, dynamic> extractedImage,
    List<Map<String, dynamic>>? existingImages,
  }) async {
    try {
      if (_authToken == null) {
        await loginFRS();
      }
      
      // Get current subject to preserve existing images
      final currentSubject = await getSubject(subjectId);
      
      // Build images array - preserve existing images and add new one
      final images = <Map<String, dynamic>>[];
      
      // Add primary image if exists
      if (currentSubject['image'] != null) {
        final primaryImage = Map<String, dynamic>.from(currentSubject['image']);
        images.add({
          'url': primaryImage['url'],
          'features': primaryImage['features'],
          'isPrimary': true,
          'attributes': primaryImage['attributes'] ?? {'age': [0], 'gender': [0]},
          'featuresId': primaryImage['featuresId'] ?? '',
          'objectType': primaryImage['objectType'] ?? 1,
          'validUntil': primaryImage['validUntil'],
          'imageSource': primaryImage['imageSource'] ?? 1,
          'landmarkScore': primaryImage['landmarkScore'] ?? 0,
          'featuresQuality': primaryImage['featuresQuality'] ?? 0,
          'feNetwork': primaryImage['feNetwork'] ?? 'face_fe_v11.5.0_tensorrt.json',
        });
      }
      
      // Add existing otherImages
      if (currentSubject['otherImages'] != null) {
        final otherImages = currentSubject['otherImages'] as List;
        for (final img in otherImages) {
          final imageData = Map<String, dynamic>.from(img);
          images.add({
            'url': imageData['url'],
            'features': imageData['features'],
            'isPrimary': false,
            'attributes': imageData['attributes'] ?? {'age': [0], 'gender': [0]},
            'featuresId': imageData['featuresId'] ?? '',
            'objectType': imageData['objectType'] ?? 1,
            'validUntil': imageData['validUntil'],
            'imageSource': imageData['imageSource'] ?? 1,
            'landmarkScore': imageData['landmarkScore'] ?? 0,
            'featuresQuality': imageData['featuresQuality'] ?? 0,
            'feNetwork': imageData['feNetwork'] ?? 'face_fe_v11.5.0_tensorrt.json',
          });
        }
      }
      
      // Add new extracted image as non-primary
      images.add({
        'backup': extractedImage['backup'],
        'featuresQuality': extractedImage['featuresQuality'] ?? 0,
        'features': extractedImage['features'],
        'url': extractedImage['url'],
        'objectType': extractedImage['objectType'] ?? 1,
        'landmarkScore': extractedImage['landmarkScore'] ?? 82,
        'attributes': extractedImage['attributes'] ?? {'age': [34.9], 'gender': [1]},
        'feNetwork': 'face_fe_v11.5.0_tensorrt.json',
        'isPrimary': false,
      });
      
      // PATCH request to update subject
      final patchUrl = '$frsBaseUrl/subjects/$subjectId';
      
      final response = await http.patch(
        Uri.parse(patchUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_authToken',
          if (_cookies != null) 'Cookie': _cookies!,
        },
        body: jsonEncode({'images': images}),
      ).timeout(const Duration(seconds: 15));
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else if (response.statusCode == 401) {
        await loginFRS();
        return updateSubjectImages(
          subjectId: subjectId,
          extractedImage: extractedImage,
          existingImages: existingImages,
        );
      } else {
        final errorBody = response.body.isNotEmpty ? response.body : 'Unknown error';
        throw Exception('Failed to update subject: ${response.statusCode} - $errorBody');
      }
    } catch (e) {
      throw Exception('Error updating subject images: $e');
    }
  }
  
  /// Clear authentication (useful for logout or token refresh)
  static void clearAuth() {
    _authToken = null;
    _cookies = null;
  }
}

