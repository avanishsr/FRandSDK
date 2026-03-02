import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:open_filex/open_filex.dart';
import 'home_tab.dart';
import '../services/employee_service.dart';
import '../services/auth_service.dart';
import '../services/aadhaar_service.dart';
import '../config/api_config.dart';
import '../main.dart';
import '../utils/app_text_styles.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  final EmployeeService _employeeService = EmployeeService();
  final AadhaarService _aadhaarService = AadhaarService();
  final ImagePicker _imagePicker = ImagePicker();
  Map<String, dynamic>? _employeeData;
  bool _isLoading = true;
  bool _isUpdatingPhoto = false;
  String? _errorMessage;
  String? _departmentName;
  String? _designationName;
  String? _locationName;
  String? _profilePhotoUrl;
  bool _isValidatingAadhaar = false;
  bool _aadhaarVerified = false;
  String? _aadhaarPhoto;

  @override
  void initState() {
    super.initState();
    _fetchEmployeeData();
  }

  Future<void> _fetchEmployeeData() async {
    try {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });

      // Determine the current user's employee ID
      final authService = AuthService();
      final userData = await authService.getUserData();
      final employeeId = userData?['user_reference_id']?.toString() ??
          userData?['userReferenceId']?.toString() ??
          userData?['userEmpId']?.toString();

      if (employeeId == null) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'No employee ID found for current user';
        });
        return;
      }

      // Fetch full employee details
      final employeeDetails = await _employeeService.getEmployeeDetails(employeeId.toString());

      // Fetch department, designation, and location names if IDs are present
      String? deptName;
      String? desigName;
      String? locName;

      if (employeeDetails['department_id'] != null) {
        deptName = await _employeeService.getDepartmentName(employeeDetails['department_id'].toString());
      }
      if (employeeDetails['designation_id'] != null) {
        desigName = await _employeeService.getDesignationName(employeeDetails['designation_id'].toString());
      }
      if (employeeDetails['employee_location_id'] != null) {
        locName = await _employeeService.getLocationName(employeeDetails['employee_location_id'].toString());
      }

      // Debug: Print all photo-related fields from API response
      debugPrint('=== Profile Photo Debug ===');
      debugPrint('employee_profile_photo: ${employeeDetails['employee_profile_photo'] != null ? (employeeDetails['employee_profile_photo'].toString().length > 50 ? "${employeeDetails['employee_profile_photo'].toString().substring(0, 50)}..." : employeeDetails['employee_profile_photo'].toString()) : 'null'}');
      debugPrint('employee_photo_url: ${employeeDetails['employee_photo_url']}');
      debugPrint('profile_photo_url: ${employeeDetails['profile_photo_url']}');
      debugPrint('employee_photo: ${employeeDetails['employee_photo']}');
      debugPrint('employee_selfie_photo: ${employeeDetails['employee_selfie_photo'] != null ? (employeeDetails['employee_selfie_photo'].toString().length > 50 ? "${employeeDetails['employee_selfie_photo'].toString().substring(0, 50)}..." : employeeDetails['employee_selfie_photo'].toString()) : 'null'}');
      
      // Get profile photo URL - check for employee_photo_url from API response
      // Also check employee_profile_photo (base64) which is set by /upload-selfie route
      final photoUrl = employeeDetails['employee_photo_url'] ?? 
                       employeeDetails['profile_photo_url'] ??
                       employeeDetails['employee_photo'];
      
      // Check for employee_profile_photo (base64) - this is what /upload-selfie sets
      // This is the PRIMARY field for profile photos uploaded via the app
      // Also check employee_selfie_photo as fallback (some endpoints might use this)
      final profilePhotoBase64 = employeeDetails['employee_profile_photo'] ?? 
                                 employeeDetails['employee_selfie_photo'];
      
      String? fullPhotoUrl;
      
      // Priority 1: Use base64 profile photo if available (from /upload-selfie)
      // This is the most reliable source after uploading via the app
      if (profilePhotoBase64 != null && profilePhotoBase64.toString().isNotEmpty) {
        final base64String = profilePhotoBase64.toString().trim();
        // Skip if it's just whitespace or "null" string
        if (base64String != 'null' && base64String.isNotEmpty && base64String.length > 50) {
          try {
            if (base64String.startsWith('data:image')) {
              // Already has data URI prefix - validate it's valid base64
              final parts = base64String.split(',');
              if (parts.length == 2 && parts[1].isNotEmpty) {
                fullPhotoUrl = base64String;
                debugPrint('✅ Using base64 photo with data URI prefix (length: ${base64String.length})');
              }
            } else {
              // Add data URI prefix if missing - backend saves as plain base64
              // Try to detect image type, default to jpeg
              String imageType = 'jpeg';
              // Check if it looks like PNG (starts with iVBORw0KGgo)
              if (base64String.startsWith('iVBORw0KGgo')) {
                imageType = 'png';
              }
              fullPhotoUrl = 'data:image/$imageType;base64,$base64String';
              debugPrint('✅ Using base64 photo, added data URI prefix (type: $imageType, length: ${base64String.length})');
            }
          } catch (e) {
            debugPrint('❌ Error processing base64 photo: $e');
          }
        } else {
          debugPrint('⚠️ Base64 photo string is too short or invalid: ${base64String.length} chars');
        }
      }
      
      // Priority 2: Use photoUrl if no base64 profile photo
      if (fullPhotoUrl == null && photoUrl != null && photoUrl.toString().isNotEmpty) {
        final photoUrlString = photoUrl.toString().trim();
        if (photoUrlString != 'null' && photoUrlString.isNotEmpty) {
          if (photoUrlString.startsWith('http://') || photoUrlString.startsWith('https://')) {
            // Already a full URL - add cache-busting parameter to force refresh
            final uri = Uri.parse(photoUrlString);
            fullPhotoUrl = uri.replace(queryParameters: {
              ...uri.queryParameters,
              't': DateTime.now().millisecondsSinceEpoch.toString(),
            }).toString();
            debugPrint('Using HTTP URL with cache-busting: $fullPhotoUrl');
          } else if (photoUrlString.startsWith('data:image')) {
            // Base64 image data
            fullPhotoUrl = photoUrlString;
            debugPrint('Using base64 photo from photoUrl field');
          } else if (photoUrlString.startsWith('/')) {
            // Absolute path from server root - add cache-busting
            fullPhotoUrl = '${ApiConfig.currentBaseUrl}$photoUrlString?t=${DateTime.now().millisecondsSinceEpoch}';
            debugPrint('Using absolute path URL: $fullPhotoUrl');
          } else {
            // Relative path - construct full URL with cache-busting
            fullPhotoUrl = '${ApiConfig.currentBaseUrl}/uploads/employee/$employeeId/$photoUrlString?t=${DateTime.now().millisecondsSinceEpoch}';
            debugPrint('Using relative path URL: $fullPhotoUrl');
          }
        }
      }
      
      // Check if Aadhaar photo exists and mark as verified
      final aadhaarPhoto = employeeDetails['employee_aadhaar_photo'];
      bool aadhaarVerified = false;
      String? aadhaarPhotoUrl;
      if (aadhaarPhoto != null && aadhaarPhoto.toString().isNotEmpty) {
        aadhaarVerified = true;
        final aadhaarPhotoString = aadhaarPhoto.toString();
        if (aadhaarPhotoString.startsWith('data:image')) {
          aadhaarPhotoUrl = aadhaarPhotoString;
        } else {
          // Assume it's base64 without data URI prefix
          aadhaarPhotoUrl = 'data:image/jpeg;base64,$aadhaarPhotoString';
        }
      }
      
      debugPrint('Final profile photo URL: $fullPhotoUrl');
      debugPrint('=== End Profile Photo Debug ===');

      setState(() {
        _employeeData = employeeDetails;
        _departmentName = deptName;
        _designationName = desigName;
        _locationName = locName;
        _profilePhotoUrl = fullPhotoUrl;
        _aadhaarVerified = aadhaarVerified;
        _aadhaarPhoto = aadhaarPhotoUrl;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error loading employee data: ${e.toString()}';
      });
    }
  }

  String _formatDate(dynamic dateValue) {
    if (dateValue == null) return 'N/A';
    if (dateValue is String) {
      try {
        final date = DateTime.parse(dateValue);
        return '${date.day}/${date.month}/${date.year}';
      } catch (e) {
        return dateValue.toString();
      }
    }
    return dateValue.toString();
  }

  String _formatAadhar(dynamic aadhar) {
    if (aadhar == null) return 'N/A';
    // Convert to String safely - handle both int and String
    final str = aadhar is String ? aadhar : aadhar.toString();
    if (str.length >= 12) {
      return '${str.substring(0, 4)}-${str.substring(4, 8)}-${str.substring(8, 12)}';
    }
    return str;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            Text(_errorMessage!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _fetchEmployeeData,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_employeeData == null) {
      return const Center(child: Text('No employee data available'));
    }

    final employee = _employeeData!;
    final employeeName = employee['employee_name'] ?? 'N/A';
    final initials = _getInitials(employeeName);
    final status = employee['employee_status'] ?? 'active';

    return RefreshIndicator(
      onRefresh: _fetchEmployeeData,
      child: ListView(
        children: [
          // Enhanced Profile Header
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.primaryContainer,
                ],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const SizedBox(height: 16),
                    Stack(
                      children: [
                        GestureDetector(
                          onTap: _profilePhotoUrl != null ? () => _viewProfilePhoto() : null,
                          child: CircleAvatar(
                            radius: 50,
                            backgroundColor: Colors.white,
                            child: CircleAvatar(
                              radius: 48,
                              backgroundColor: Theme.of(context).colorScheme.surface,
                              backgroundImage: _buildProfileImageProvider(),
                              child: _profilePhotoUrl == null
                                  ? Text(
                                      initials,
                                      style: TextStyle(
                                        fontSize: 32,
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(context).colorScheme.primary,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.camera_alt, color: Colors.white, size: 16),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: _isUpdatingPhoto ? null : _updateProfilePhoto,
                              tooltip: 'Update Photo',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      employeeName,
                      style: AppTextStyles.welcomeText(context).copyWith(
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: status.toLowerCase() == 'active'
                            ? Colors.green.withOpacity(0.2)
                            : Colors.grey.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: status.toLowerCase() == 'active'
                              ? Colors.green
                              : Colors.grey,
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: status.toLowerCase() == 'active'
                                  ? Colors.green
                                  : Colors.grey,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            status.toString().toUpperCase(),
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),

          // Download ID Card Button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ElevatedButton.icon(
              onPressed: _isLoading ? null : _handleDownloadIdCard,
              icon: const Icon(Icons.badge_outlined),
              label: const Text('Download ID Card'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ),

          // Personal Information Card
          HomeCard(
            title: 'Personal Information',
            child: Column(
              children: [
                _ProfileInfoTile(
                  icon: Icons.description_outlined,
                  label: 'EPF/GPF Number',
                  value: employee['cpf_gpf_no_id'] ?? 'N/A',
                ),
                const Divider(),
                _ProfileInfoTile(
                  icon: Icons.phone_outlined,
                  label: 'Contact Number',
                  value: employee['phone_number'] ?? 'N/A',
                ),
                const Divider(),
                _AadhaarValidationTile(
                  icon: Icons.credit_card_outlined,
                  label: 'Aadhaar Number',
                  value: _formatAadhar(employee['employee_aadhaar_number']),
                  aadhaarNumber: employee['employee_aadhaar_number']?.toString() ?? '',
                  isVerified: _aadhaarVerified,
                  aadhaarPhoto: _aadhaarPhoto,
                  isValidating: _isValidatingAadhaar,
                  onValidate: _handleValidateAadhaar,
                  onVerified: (photo) {
                    setState(() {
                      _aadhaarVerified = true;
                      _aadhaarPhoto = photo;
                    });
                  },
                ),
                const Divider(),
                _ProfileInfoTile(
                  icon: Icons.email_outlined,
                  label: 'Email Address',
                  value: employee['email_address'] ?? 'N/A',
                ),
              ],
            ),
          ),

          // Employment Details Card
          HomeCard(
            title: 'Employment Details',
            child: Column(
              children: [
                _ProfileInfoTile(
                  icon: Icons.business_outlined,
                  label: 'Department',
                  value: _departmentName ?? 'N/A',
                ),
                const Divider(),
                _ProfileInfoTile(
                  icon: Icons.work_outline,
                  label: 'Designation',
                  value: _designationName ?? 'N/A',
                ),
                const Divider(),
                _ProfileInfoTile(
                  icon: Icons.calendar_today_outlined,
                  label: 'Join Date',
                  value: _formatDate(employee['joining_date']),
                ),
                const Divider(),
                _ProfileInfoTile(
                  icon: Icons.location_on_outlined,
                  label: 'Location',
                  value: _locationName ?? 'N/A',
                ),
              ],
            ),
          ),

          // Three Photo Upload Card
          HomeCard(
            title: 'Face Recognition Photos',
            child: _ThreePhotoUploadSection(
              employeeAadhaar: employee['employee_aadhaar_number']?.toString() ?? '',
              employeeService: _employeeService,
            ),
          ),

          // Logout Button
          Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton.icon(
              onPressed: _handleLogout,
              icon: const Icon(Icons.logout),
              label: const Text('Logout'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
                minimumSize: const Size(double.infinity, 48),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Future<void> _handleDownloadIdCard() async {
    if (_employeeData == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Employee data not loaded')),
      );
      return;
    }

    // Use the MongoDB _id field which is what the backend expects
    final employeeId = _employeeData!['_id']?.toString() ?? 
                       _employeeData!['id']?.toString();
    
    // Debug: Print the employee ID being used
    print('Downloading ID card for employee ID: $employeeId');
    final employeeName = _employeeData!['employee_name'] ?? 'Employee';

    if (employeeId == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Employee ID not found')),
      );
      return;
    }

    try {
      if (!mounted) return;
      
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Downloading ID card...'),
                ],
              ),
            ),
          ),
        ),
      );

      final filePath = await _employeeService.downloadEmployeeIdCard(
        employeeId,
        employeeName.toString(),
      );
      
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading dialog

      final fileName = filePath.split(RegExp(r'[\\/]')).last;
      final folderPath = filePath.replaceFirst(RegExp(r'[\\/]'+RegExp.escape(fileName)+r'$'), '');

      // Show info + open the PDF so user can Save/Share from their viewer
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ID card downloaded: $fileName\nFolder: $folderPath'),
        ),
      );

      await OpenFilex.open(filePath);
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading dialog if still open
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to download ID card: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _handleLogout() async {
    // Show confirmation dialog
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (shouldLogout == true) {
      try {
        final authService = AuthService();
        await authService.logout();
        
        if (!mounted) return;
        
        // Navigate to login page and clear navigation stack
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error during logout: ${e.toString()}')),
        );
      }
    }
  }

  String _getInitials(String name) {
    if (name.isEmpty) return 'N/A';
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return (parts[0][0] + parts[1][0]).toUpperCase();
    }
    return name.substring(0, name.length > 2 ? 2 : name.length).toUpperCase();
  }

  ImageProvider? _buildProfileImageProvider() {
    if (_profilePhotoUrl == null || _profilePhotoUrl!.isEmpty) {
      return null;
    }

    try {
      if (_profilePhotoUrl!.startsWith('data:image')) {
        // Handle base64 image
        final parts = _profilePhotoUrl!.split(',');
        if (parts.length == 2 && parts[1].isNotEmpty) {
          try {
            final decodedBytes = base64Decode(parts[1]);
            return MemoryImage(decodedBytes) as ImageProvider;
          } catch (e) {
            debugPrint('Error decoding base64 image: $e');
            return null;
          }
        }
        return null;
      } else {
        // Handle network image
        return NetworkImage(
          _profilePhotoUrl!,
          headers: {
            'Cache-Control': 'no-cache',
            'Pragma': 'no-cache',
          },
        );
      }
    } catch (e) {
      debugPrint('Error building image provider: $e');
      return null;
    }
  }

  Future<void> _viewProfilePhoto() async {
    if (_profilePhotoUrl == null) return;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: _profilePhotoUrl!.startsWith('data:image')
                    ? Image.memory(
                        base64Decode(
                          _profilePhotoUrl!.split(',')[1],
                        ),
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) {
                          return const Center(
                            child: Icon(Icons.error_outline, color: Colors.white, size: 64),
                          );
                        },
                      )
                    : Image.network(
                        _profilePhotoUrl!,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) {
                          return const Center(
                            child: Icon(Icons.error_outline, color: Colors.white, size: 64),
                          );
                        },
                      ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(ctx).pop(),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _updateProfilePhoto() async {
    try {
      // Show image source selection
      final ImageSource? source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Take Photo'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Choose from Gallery'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.cancel),
                title: const Text('Cancel'),
                onTap: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      );

      if (source == null) return;

      // Pick image
      final XFile? pickedFile = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1024,
        maxHeight: 1024,
      );

      if (pickedFile == null) return;

      final File imageFile = File(pickedFile.path);

      // Get employee Aadhaar number from employee data
      if (_employeeData == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Employee data not loaded')),
        );
        return;
      }

      final aadhaarNumber = _employeeData!['employee_aadhaar_number']?.toString();
      if (aadhaarNumber == null || aadhaarNumber.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aadhaar number not found for employee')),
        );
        return;
      }

      // Show loading
      setState(() {
        _isUpdatingPhoto = true;
      });

      // Upload photo using /upload-selfie route
      await _aadhaarService.uploadSelfie(
        aadhaarNumber: aadhaarNumber,
        selfieFile: imageFile,
        fieldName: 'employee_photo',
      );

      if (!mounted) return;
      
      // Clear the current photo URL to force refresh
      setState(() {
        _profilePhotoUrl = null;
        _isUpdatingPhoto = false;
      });
      
      // Show success message
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile photo updated successfully'),
          backgroundColor: Colors.green,
        ),
      );

      // Wait a moment for server to process and save to database
      // Increased delay to ensure backend has time to save the photo
      await Future.delayed(const Duration(milliseconds: 2000));
      
      // Refresh employee data to get updated photo URL
      // Retry up to 5 times if photo is not found (in case of slow DB updates)
      int retryCount = 0;
      const maxRetries = 5;
      bool photoFound = false;
      
      while (retryCount < maxRetries && !photoFound && mounted) {
        // Force a fresh fetch by clearing any cached data
        await _fetchEmployeeData();
        
        // Check if photo was loaded - wait a bit for state to update
        await Future.delayed(const Duration(milliseconds: 500));
        
        if (_profilePhotoUrl != null && _profilePhotoUrl!.isNotEmpty) {
          photoFound = true;
          debugPrint('✅ Profile photo successfully loaded after ${retryCount + 1} attempt(s)');
          debugPrint('Profile photo URL type: ${_profilePhotoUrl!.startsWith('data:image') ? 'base64' : 'URL'}');
        } else {
          retryCount++;
          if (retryCount < maxRetries) {
            debugPrint('⏳ Profile photo not found, retrying... (attempt $retryCount/$maxRetries)');
            // Increase delay between retries
            await Future.delayed(Duration(milliseconds: 1000 * retryCount));
          }
        }
      }
      
      if (!photoFound && mounted) {
        debugPrint('⚠️ Warning: Profile photo not found after $maxRetries attempts.');
        debugPrint('The photo was uploaded successfully but may still be processing on the server.');
        // Show a message to the user
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Photo uploaded. Please pull down to refresh if it doesn\'t appear.'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUpdatingPhoto = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update profile photo: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _handleValidateAadhaar(String aadhaarNumber) async {
    // Validate Aadhaar format
    if (!RegExp(r'^\d{12}$').hasMatch(aadhaarNumber)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid 12-digit Aadhaar number'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isValidatingAadhaar = true;
    });

    try {
      // Step 1: Request OTP - ensure aadhaarNumber is a String
      final aadhaarStr = aadhaarNumber.toString().trim();
      final response = await _aadhaarService.verifyAadhaar(aadhaarStr);
      
      if (!mounted) return;

      if (response['code'] == 200 && response['success'] == true) {
        // Extract reference_id and convert to String (it might be int or String)
        final referenceIdValue = response['data']?['reference_id'];
        final referenceId = referenceIdValue?.toString();
        final message = response['data']?['message']?.toString() ?? 'OTP sent successfully!';

        if (referenceId == null || referenceId.isEmpty) {
          setState(() {
            _isValidatingAadhaar = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to get reference ID'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }

        // Reset loading state before showing dialog
        setState(() {
          _isValidatingAadhaar = false;
        });

        // Show success message that OTP was sent
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 2),
            ),
          );
        }

        // Wait a moment for the snackbar to show, then show OTP dialog
        await Future.delayed(const Duration(milliseconds: 500));

        // Show OTP dialog
        // The dialog handles success/error internally and closes automatically on success
        if (mounted) {
          await _showOtpDialog(referenceId, aadhaarNumber);
          
          // Reset loading state after dialog closes
          if (mounted) {
            setState(() {
              _isValidatingAadhaar = false;
            });
          }
        }
      } else {
        final errorMessage = response['message'] ?? 
                           response['data']?['message'] ?? 
                           'Failed to verify Aadhaar';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isValidatingAadhaar = false;
        });
      }
    }
  }

  Future<bool?> _showOtpDialog(String referenceId, String aadhaarNumber) async {
    final otpController = TextEditingController();
    bool isVerifying = false;

    if (!mounted) return false;

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.verified_user, color: Colors.blue),
              SizedBox(width: 8),
              Text('Verify Aadhaar OTP'),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'An OTP has been sent to your registered mobile number. Please enter the 6-digit OTP to verify your Aadhaar.',
                  style: TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: otpController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  autofocus: true,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 8,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Enter 6-digit OTP',
                    hintText: '000000',
                    hintStyle: TextStyle(
                      fontSize: 24,
                      letterSpacing: 8,
                      color: Colors.grey.shade400,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      ),
                    ),
                    prefixIcon: const Icon(Icons.lock_outline),
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                  enabled: !isVerifying,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isVerifying
                  ? null
                  : () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isVerifying
                  ? null
                  : () async {
                    final otp = otpController.text.trim();
                    if (otp.length != 6) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a valid 6-digit OTP'),
                          backgroundColor: Colors.red,
                        ),
                      );
                      return;
                    }

                    setDialogState(() {
                      isVerifying = true;
                    });

                    try {
                      // Ensure all parameters are strings
                      final response = await _aadhaarService.verifyAadhaarOtp(
                        aadhaarNumber: aadhaarNumber.toString().trim(),
                        referenceId: referenceId.toString().trim(),
                        otp: otp.trim(),
                      );

                      // Backend returns { success: true, message: "...", photo: "..." }
                      // Check for success field (not code)
                      if (response['success'] == true) {
                        final photo = response['photo'];
                        final successMessage = response['message'] ?? 'Aadhaar verified successfully!';
                        
                        // Stop the loading state first
                        setDialogState(() {
                          isVerifying = false;
                        });
                        
                        // Close dialog
                        Navigator.of(dialogContext).pop(true);
                        
                        // Wait for dialog to fully close before showing snackbar and refreshing
                        await Future.delayed(const Duration(milliseconds: 300));
                        
                        if (!mounted) return;
                        
                        if (photo != null) {
                          // Call _onVerified which will refresh the data
                          _onVerified(photo);
                        } else {
                          // Still refresh data even if photo not received
                          _fetchEmployeeData();
                        }
                        
                        // Show success message in main context (green)
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(successMessage),
                            backgroundColor: Colors.green,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      } else {
                        // Verification failed
                        final errorMessage = response['message'] ?? 
                                           'Invalid OTP. Please try again.';
                        setDialogState(() {
                          isVerifying = false;
                        });
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(
                            content: Text(errorMessage),
                            backgroundColor: Colors.red,
                            duration: const Duration(seconds: 3),
                          ),
                        );
                      }
                    } catch (e) {
                      setDialogState(() {
                        isVerifying = false;
                      });
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        SnackBar(
                          content: Text('Error: ${e.toString()}'),
                          backgroundColor: Colors.red,
                          duration: const Duration(seconds: 3),
                        ),
                      );
                    }
                  },
              child: isVerifying
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Verify'),
            ),
          ],
        ),
      ),
    );
  }

  void _onVerified(String photo) {
    setState(() {
      _aadhaarVerified = true;
      _aadhaarPhoto = photo;
    });
    // Refresh employee data to get updated Aadhaar verification status
    // This will update the UI with the verified status
    _fetchEmployeeData();
  }
}

class _ThreePhotoUploadSection extends StatefulWidget {
  final String employeeAadhaar;
  final EmployeeService employeeService;

  const _ThreePhotoUploadSection({
    required this.employeeAadhaar,
    required this.employeeService,
  });

  @override
  State<_ThreePhotoUploadSection> createState() => _ThreePhotoUploadSectionState();
}

class _ThreePhotoUploadSectionState extends State<_ThreePhotoUploadSection> {
  final ImagePicker _imagePicker = ImagePicker();
  File? _frontPhoto;
  File? _leftPhoto;
  File? _rightPhoto;
  bool _isUploading = false;
  bool _isLoading = true;
  
  // Store existing photos from database (base64 strings)
  String? _existingFrontPhoto;
  String? _existingLeftPhoto;
  String? _existingRightPhoto;
  
  @override
  void initState() {
    super.initState();
    _loadExistingPhotos();
  }
  
  Future<void> _loadExistingPhotos() async {
    try {
      setState(() => _isLoading = true);
      
      // Get current user's employee ID
      final authService = AuthService();
      final userData = await authService.getUserData();
      final employeeId = userData?['user_reference_id']?.toString() ??
          userData?['userReferenceId']?.toString() ??
          userData?['userEmpId']?.toString();

      if (employeeId == null || employeeId.isEmpty) {
        setState(() => _isLoading = false);
        return;
      }

      // Fetch employee details to get existing photos
      final employeeDetails = await widget.employeeService.getEmployeeDetails(employeeId);
      
      // Extract photos from employee_selfie_photos object
      final selfiePhotos = employeeDetails['employee_selfie_photos'];
      if (selfiePhotos is Map) {
        setState(() {
          _existingFrontPhoto = selfiePhotos['front']?.toString();
          _existingLeftPhoto = selfiePhotos['left']?.toString();
          _existingRightPhoto = selfiePhotos['right']?.toString();
          
          // Only set if not empty
          if (_existingFrontPhoto != null && _existingFrontPhoto!.isEmpty) {
            _existingFrontPhoto = null;
          }
          if (_existingLeftPhoto != null && _existingLeftPhoto!.isEmpty) {
            _existingLeftPhoto = null;
          }
          if (_existingRightPhoto != null && _existingRightPhoto!.isEmpty) {
            _existingRightPhoto = null;
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading existing photos: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _pickPhoto(String type) async {
    try {
      final ImageSource? source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Take Photo'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Choose from Gallery'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.cancel),
                title: const Text('Cancel'),
                onTap: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        ),
      );

      if (source == null) return;

      final XFile? pickedFile = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1024,
        maxHeight: 1024,
      );

      if (pickedFile == null) return;

      // Copy the file to a permanent location to avoid PathNotFoundException
      final Directory appDocDir = await getApplicationDocumentsDirectory();
      final String fileName = '${type}_${DateTime.now().millisecondsSinceEpoch}${path.extension(pickedFile.path)}';
      final String permanentPath = path.join(appDocDir.path, fileName);
      
      // Copy the picked file to permanent location
      final File permanentFile = await File(pickedFile.path).copy(permanentPath);

      setState(() {
        if (type == 'front') {
          _frontPhoto = permanentFile;
        } else if (type == 'left') {
          _leftPhoto = permanentFile;
        } else if (type == 'right') {
          _rightPhoto = permanentFile;
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error picking photo: ${e.toString()}')),
      );
    }
  }

  Future<void> _uploadPhotos() async {
    if (_frontPhoto == null && _leftPhoto == null && _rightPhoto == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one photo')),
      );
      return;
    }

    if (widget.employeeAadhaar.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aadhaar number is required')),
      );
      return;
    }

    setState(() {
      _isUploading = true;
    });

    try {
      final result = await widget.employeeService.uploadEmployeeSelfies(
        aadhaarNumber: widget.employeeAadhaar,
        frontPhoto: _frontPhoto,
        leftPhoto: _leftPhoto,
        rightPhoto: _rightPhoto,
      );

      if (!mounted) return;
      
      // New response format: { success, frs_id, photo_match_status, similarity_score, message }
      final success = result['success'] ?? false;
      final photoMatchStatus = result['photo_match_status'] ?? 'pending';
      final similarityScore = result['similarity_score'] ?? 0.0;
      final message = result['message'] ?? 'Upload completed';
      
      // Clear selected photos after upload attempt
      setState(() {
        _frontPhoto = null;
        _leftPhoto = null;
        _rightPhoto = null;
      });
      
      // Reload existing photos from database after successful upload
      if (success) {
        await _loadExistingPhotos();
      }
      
      // Determine message and color based on response
      String displayMessage;
      Color backgroundColor;
      
      if (success) {
        // Upload was successful
        if (photoMatchStatus == 'match') {
          displayMessage = 'Selfies uploaded and verified successfully!\n'
              'Similarity score: ${(similarityScore * 100).toStringAsFixed(1)}%';
          backgroundColor = Colors.green;
        } else if (photoMatchStatus == 'non_match') {
          displayMessage = 'Selfies uploaded but verification failed.\n'
              'Similarity score: ${(similarityScore * 100).toStringAsFixed(1)}%\n'
              '$message';
          backgroundColor = Colors.orange;
        } else {
          // pending status
          displayMessage = message.isNotEmpty ? message : 'Selfies uploaded successfully!';
          backgroundColor = Colors.green;
        }
      } else {
        // Upload failed or verification failed
        if (photoMatchStatus == 'non_match') {
          displayMessage = 'Selfies do not match with existing photos.\n'
              'Similarity score: ${(similarityScore * 100).toStringAsFixed(1)}%\n'
              '$message';
          backgroundColor = Colors.red;
        } else {
          displayMessage = message.isNotEmpty ? message : 'Failed to upload selfies';
          backgroundColor = Colors.red;
        }
      }
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(displayMessage),
          backgroundColor: backgroundColor,
          duration: Duration(seconds: photoMatchStatus == 'non_match' ? 6 : 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      
      // Extract error message
      String errorMessage = e.toString();
      if (errorMessage.contains('Exception: ')) {
        errorMessage = errorMessage.replaceFirst('Exception: ', '');
      }
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to upload selfies: $errorMessage'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  Widget _buildPhotoSlot({
    required String type,
    required String label,
    required String instruction,
    required IconData icon,
    File? photo,
    String? existingPhoto,
    required bool allPhotosUploaded,
  }) {
    // Determine if photo exists (either newly selected or from database)
    final hasPhoto = photo != null || (existingPhoto != null && existingPhoto.isNotEmpty);
    
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(
          color: hasPhoto
              ? Theme.of(context).colorScheme.primary
              : Colors.grey.shade300,
          width: hasPhoto ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
        color: hasPhoto
            ? Theme.of(context).colorScheme.primaryContainer.withOpacity(0.1)
            : null,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 24,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ),
                        if (hasPhoto && existingPhoto != null && existingPhoto.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.green.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.green, width: 1),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.check_circle,
                                  size: 12,
                                  color: Colors.green,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Uploaded',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      instruction,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: allPhotosUploaded ? null : () => _pickPhoto(type),
            child: Container(
              height: 120,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: hasPhoto
                  ? Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: photo != null
                              ? Image.file(
                                  photo,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                )
                              : existingPhoto != null && existingPhoto.isNotEmpty
                                  ? _buildExistingPhotoImage(existingPhoto)
                                  : _buildPlaceholder(),
                        ),
                        // Only show edit icon if not all three photos are uploaded
                        if (!allPhotosUploaded)
                          Positioned(
                            top: 4,
                            right: 4,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Icon(
                                Icons.edit,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                          ),
                      ],
                    )
                  : _buildPlaceholder(),
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildExistingPhotoImage(String photoData) {
    try {
      // Handle base64 strings - could be with or without data:image prefix
      String base64String;
      if (photoData.startsWith('data:image')) {
        // Has data URI prefix, extract base64 part
        base64String = photoData.split(',')[1];
      } else if (photoData.startsWith('http://') || photoData.startsWith('https://')) {
        // It's a URL, use network image
        return Image.network(
          photoData,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (context, error, stackTrace) {
            return _buildPlaceholder();
          },
        );
      } else {
        // Plain base64 string without prefix
        base64String = photoData;
      }
      
      // Decode and display base64 image
      return Image.memory(
        base64Decode(base64String),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (context, error, stackTrace) {
          return _buildPlaceholder();
        },
      );
    } catch (e) {
      debugPrint('Error displaying existing photo: $e');
      return _buildPlaceholder();
    }
  }
  
  Widget _buildPlaceholder() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.add_a_photo,
          size: 40,
          color: Colors.grey.shade400,
        ),
        const SizedBox(height: 8),
        Text(
          'Tap to add photo',
          style: TextStyle(
            color: Colors.grey.shade600,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: CircularProgressIndicator(),
        ),
      );
    }
    
    // Check if all three photos are uploaded (from database)
    final allPhotosUploaded = (_existingFrontPhoto != null && _existingFrontPhoto!.isNotEmpty) &&
                              (_existingLeftPhoto != null && _existingLeftPhoto!.isNotEmpty) &&
                              (_existingRightPhoto != null && _existingRightPhoto!.isNotEmpty);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                Icons.info_outline,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Upload three photos for better face recognition accuracy',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildPhotoSlot(
          type: 'front',
          label: 'Front View',
          instruction: 'Face the camera straight on',
          icon: Icons.face,
          photo: _frontPhoto,
          existingPhoto: _existingFrontPhoto,
          allPhotosUploaded: allPhotosUploaded,
        ),
        const SizedBox(height: 12),
        _buildPhotoSlot(
          type: 'left',
          label: 'Left Profile (45°)',
          instruction: 'Turn your head 45° to the left',
          icon: Icons.arrow_back_ios,
          photo: _leftPhoto,
          existingPhoto: _existingLeftPhoto,
          allPhotosUploaded: allPhotosUploaded,
        ),
        const SizedBox(height: 12),
        _buildPhotoSlot(
          type: 'right',
          label: 'Right Profile (45°)',
          instruction: 'Turn your head 45° to the right',
          icon: Icons.arrow_forward_ios,
          photo: _rightPhoto,
          existingPhoto: _existingRightPhoto,
          allPhotosUploaded: allPhotosUploaded,
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: (_isUploading || (_frontPhoto == null && _leftPhoto == null && _rightPhoto == null))
                ? null 
                : _uploadPhotos,
            icon: _isUploading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_upload),
            label: Text(_isUploading ? 'Uploading...' : 'Upload Photos'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileInfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _ProfileInfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              size: 20,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AadhaarValidationTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String aadhaarNumber;
  final bool isVerified;
  final String? aadhaarPhoto;
  final bool isValidating;
  final Function(String) onValidate;
  final Function(String) onVerified;

  const _AadhaarValidationTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.aadhaarNumber,
    required this.isVerified,
    this.aadhaarPhoto,
    required this.isValidating,
    required this.onValidate,
    required this.onVerified,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                        if (isVerified)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.green.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.green, width: 1),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.verified,
                                  size: 14,
                                  color: Colors.green,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Verified',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            value,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ),
                        if (!isVerified && aadhaarNumber.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: ElevatedButton.icon(
                              onPressed: isValidating ? null : () => onValidate(aadhaarNumber),
                              icon: isValidating
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                      ),
                                    )
                                  : const Icon(Icons.verified_user, size: 16),
                              label: Text(isValidating ? 'Validating...' : 'Validate'),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                minimumSize: const Size(0, 36),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isVerified && aadhaarPhoto != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Aadhaar Photo',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: aadhaarPhoto!.startsWith('data:image')
                          ? Image.memory(
                              base64Decode(
                                aadhaarPhoto!.split(',')[1],
                              ),
                              width: 150,
                              height: 150,
                              fit: BoxFit.cover,
                            )
                          : Image.network(
                              aadhaarPhoto!,
                              width: 150,
                              height: 150,
                              fit: BoxFit.cover,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}