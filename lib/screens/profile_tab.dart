import 'package:flutter/material.dart';
import 'home_tab.dart';
import '../services/employee_service.dart';
import '../services/auth_service.dart';
import '../main.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  final EmployeeService _employeeService = EmployeeService();
  Map<String, dynamic>? _employeeData;
  bool _isLoading = true;
  String? _errorMessage;
  String? _departmentName;
  String? _designationName;
  String? _locationName;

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

      // Get last updated employee from list
      final employeeList = await _employeeService.getEmployeeList();
      if (employeeList.isEmpty) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'No employees found';
        });
        return;
      }

      // Sort by updated_at to get the most recently updated employee
      employeeList.sort((a, b) {
        final aUpdated = a['updated_at'];
        final bUpdated = b['updated_at'];
        if (aUpdated == null && bUpdated == null) return 0;
        if (aUpdated == null) return 1;
        if (bUpdated == null) return -1;
        try {
          final aDate = DateTime.parse(aUpdated.toString());
          final bDate = DateTime.parse(bUpdated.toString());
          return bDate.compareTo(aDate); // Descending order (newest first)
        } catch (e) {
          return 0;
        }
      });

      // Get the last updated employee's ID
      final lastUpdatedEmployee = employeeList.first;
      final employeeId = lastUpdatedEmployee['_id'] ?? lastUpdatedEmployee['employee_id'];

      if (employeeId == null) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Invalid employee ID';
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

      setState(() {
        _employeeData = employeeDetails;
        _departmentName = deptName;
        _designationName = desigName;
        _locationName = locName;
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
                        CircleAvatar(
                          radius: 50,
                          backgroundColor: Colors.white,
                          child: CircleAvatar(
                            radius: 48,
                            backgroundColor: Theme.of(context).colorScheme.surface,
                            child: Text(
                              initials,
                              style: TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.camera_alt,
                              size: 20,
                              color: Theme.of(context).colorScheme.primary,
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
