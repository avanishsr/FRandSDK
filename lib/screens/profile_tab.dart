import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'home_tab.dart';
import '../services/employee_service.dart';
import '../services/auth_service.dart';
import '../config/api_config.dart';
import '../main.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  final EmployeeService _employeeService = EmployeeService();
  final ImagePicker _imagePicker = ImagePicker();
  Map<String, dynamic>? _employeeData;
  bool _isLoading = true;
  bool _isUpdatingPhoto = false;
  String? _errorMessage;
  String? _departmentName;
  String? _designationName;
  String? _locationName;
  String? _profilePhotoUrl;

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

      // Get profile photo URL
      final photoUrl = employeeDetails['profile_photo_url'] ?? 
                       employeeDetails['employee_photo_url'] ??
                       employeeDetails['employee_photo'];
      String? fullPhotoUrl;
      if (photoUrl != null && photoUrl.toString().isNotEmpty) {
        if (photoUrl.toString().startsWith('http')) {
          fullPhotoUrl = photoUrl.toString();
        } else {
          // Construct full URL if it's just a filename
          fullPhotoUrl = '${ApiConfig.baseUrl}/uploads/employee/$employeeId/$photoUrl';
        }
      }

      setState(() {
        _employeeData = employeeDetails;
        _departmentName = deptName;
        _designationName = desigName;
        _locationName = locName;
        _profilePhotoUrl = fullPhotoUrl;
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
    final str = aadhar.toString();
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
                              backgroundImage: _profilePhotoUrl != null
                                  ? NetworkImage(_profilePhotoUrl!)
                                  : null,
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
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.camera_alt, color: Colors.white, size: 20),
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
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      employee['employee_id'] ?? 'N/A',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: Colors.white70,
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

          // Personal Information Card
          HomeCard(
            title: 'Personal Information',
            child: Column(
              children: [
                _ProfileInfoTile(
                  icon: Icons.badge_outlined,
                  label: 'Employee ID',
                  value: employee['employee_id'] ?? 'N/A',
                ),
                const Divider(),
                _ProfileInfoTile(
                  icon: Icons.phone_outlined,
                  label: 'Contact Number',
                  value: employee['phone_number'] ?? 'N/A',
                ),
                const Divider(),
                _ProfileInfoTile(
                  icon: Icons.credit_card_outlined,
                  label: 'Aadhaar Number',
                  value: _formatAadhar(employee['employee_aadhaar_number']),
                ),
                const Divider(),
                _ProfileInfoTile(
                  icon: Icons.email_outlined,
                  label: 'Email Address',
                  value: employee['email_address'] ?? 'N/A',
                ),
                if (employee['cpf_gpf_no_id'] != null) ...[
                  const Divider(),
                  _ProfileInfoTile(
                    icon: Icons.description_outlined,
                    label: 'EPF/GPF Number',
                    value: employee['cpf_gpf_no_id'] ?? 'N/A',
                  ),
                ],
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
                child: Image.network(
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

      // Get employee ID
      final authService = AuthService();
      final userData = await authService.getUserData();
      final employeeId = userData?['user_reference_id']?.toString() ??
          userData?['userReferenceId']?.toString() ??
          userData?['userEmpId']?.toString();

      if (employeeId == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to find employee ID')),
        );
        return;
      }

      // Show loading
      setState(() {
        _isUpdatingPhoto = true;
      });

      // Upload photo
      final updatedData = await _employeeService.updateEmployeeProfilePhoto(
        employeeId,
        imageFile,
      );

      // Update local state with new photo URL
      final photoUrl = updatedData['profile_photo_url'] ?? 
                       updatedData['employee_photo_url'] ??
                       updatedData['employee_photo'];
      String? fullPhotoUrl;
      if (photoUrl != null && photoUrl.toString().isNotEmpty) {
        if (photoUrl.toString().startsWith('http')) {
          fullPhotoUrl = photoUrl.toString();
        } else {
          fullPhotoUrl = '${ApiConfig.baseUrl}/uploads/employee/$employeeId/$photoUrl';
        }
      }

      if (!mounted) return;
      setState(() {
        _profilePhotoUrl = fullPhotoUrl;
        _isUpdatingPhoto = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo updated successfully')),
      );

      // Refresh employee data to get updated info
      await _fetchEmployeeData();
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
