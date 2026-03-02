import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/employee_service.dart';
import '../services/attendance_service.dart';
import '../services/aadhaar_service.dart';
import '../services/auth_service.dart';
import '../config/api_config.dart';
import '../utils/date_utils.dart' as DateUtil;
import '../utils/app_text_styles.dart';

class HomeCard extends StatelessWidget {
  final String title;
  final Widget child;
  const HomeCard({super.key, required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: AppTextStyles.cardTitle(context),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final EmployeeService _employeeService = EmployeeService();
  final AttendanceService _attendanceService = AttendanceService();
  final AadhaarService _aadhaarService = AadhaarService();

  Map<String, dynamic>? _employeeData;
  Map<String, dynamic>? _todayAttendance;
  Map<String, dynamic>? _monthSummary;
  int _unreadNotifications = 0;
  bool _isLoading = true;
  String? _departmentName;
  String? _profilePhotoUrl;

  @override
  void initState() {
    super.initState();
    _fetchDashboardData();
  }

  Future<void> _fetchDashboardData() async {
    try {
      setState(() => _isLoading = true);

      // Get current user's employee ID directly from auth (like profile tab does)
      final authService = AuthService();
      final userData = await authService.getUserData();
      final userReferenceId = userData?['user_reference_id']?.toString() ??
          userData?['userReferenceId']?.toString() ??
          userData?['userEmpId']?.toString();

      if (userReferenceId == null || userReferenceId.isEmpty) {
        setState(() {
          _isLoading = false;
          _employeeData = null;
          _departmentName = null;
          _profilePhotoUrl = null;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No employee ID found for current user')),
          );
        }
        return;
      }

      // Fetch employee details first (needed for department lookup)
      final employeeDetails = await _employeeService.getEmployeeDetails(userReferenceId);
      final employeeId = employeeDetails['employee_id']?.toString() ?? userReferenceId;
      
      // Get department name if available
      String? deptName;
      if (employeeDetails['department_id'] != null) {
        try {
          deptName = await _employeeService.getDepartmentName(employeeDetails['department_id'].toString());
        } catch (e) {
          // If department lookup fails, continue without department name
          deptName = null;
        }
      }

      // Extract profile photo URL (same logic as Profile tab)
      final photoUrl = employeeDetails['employee_photo_url'] ?? 
                       employeeDetails['profile_photo_url'] ??
                       employeeDetails['employee_photo'];
      
      // Check for employee_profile_photo (base64) - this is what /upload-selfie sets
      // This is the PRIMARY field for profile photos uploaded via the app
      final profilePhotoBase64 = employeeDetails['employee_profile_photo'] ?? 
                                 employeeDetails['employee_selfie_photo'];
      
      String? fullPhotoUrl;
      
      // Priority 1: Use base64 profile photo if available (from /upload-selfie)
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
            }
          } catch (e) {
            debugPrint('Error processing base64 photo in home tab: $e');
          }
        }
      }
      
      // Priority 2: Use photoUrl if no base64 profile photo
      if (fullPhotoUrl == null && photoUrl != null && photoUrl.toString().isNotEmpty) {
        final photoUrlString = photoUrl.toString().trim();
        if (photoUrlString != 'null' && photoUrlString.isNotEmpty) {
          if (photoUrlString.startsWith('http://') || photoUrlString.startsWith('https://')) {
            final uri = Uri.parse(photoUrlString);
            fullPhotoUrl = uri.replace(queryParameters: {
              ...uri.queryParameters,
              't': DateTime.now().millisecondsSinceEpoch.toString(),
            }).toString();
          } else if (photoUrlString.startsWith('data:image')) {
            fullPhotoUrl = photoUrlString;
          } else if (photoUrlString.startsWith('/')) {
            fullPhotoUrl = '${ApiConfig.currentBaseUrl}$photoUrlString?t=${DateTime.now().millisecondsSinceEpoch}';
          } else {
            fullPhotoUrl = '${ApiConfig.currentBaseUrl}/uploads/employee/$employeeId/$photoUrlString?t=${DateTime.now().millisecondsSinceEpoch}';
          }
        }
      }

      // Fetch monthly attendance + summary for the logged-in employee via ReportsController
      final now = DateTime.now();
      final monthlyData = await _attendanceService.getEmployeeMonthlyAttendanceFromReports(
        employeeMongoId: userReferenceId,
        month: now,
      );

      Map<String, dynamic>? todayAttendance;
      Map<String, dynamic>? monthSummary;

      if (monthlyData.isNotEmpty) {
        final attendanceList = List<Map<String, dynamic>>.from(
          monthlyData['attendance'] ?? const [],
        );

        final todayStr =
            '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

        Map<String, dynamic>? todayRecord;
        for (final record in attendanceList) {
          if (record['formatted_date']?.toString() == todayStr) {
            todayRecord = Map<String, dynamic>.from(record);
            break;
          }
        }

        if (todayRecord != null) {
          final firstIn = todayRecord['formatted_first_in_time']?.toString();
          final lastOut = todayRecord['formatted_last_out_time']?.toString();

          String? inIso;
          String? outIso;
          if (firstIn != null && firstIn.isNotEmpty && firstIn != 'null') {
            inIso = '${todayStr}T$firstIn';
          }
          if (lastOut != null && lastOut.isNotEmpty && lastOut != 'null') {
            outIso = '${todayStr}T$lastOut';
          }

          todayAttendance = {
            'has_attendance': inIso != null || outIso != null,
            'check_in_time': inIso,
            'check_out_time': outIso,
          };
        } else {
          todayAttendance = {
            'has_attendance': false,
            'check_in_time': null,
            'check_out_time': null,
          };
        }

        final presentDays = (monthlyData['total_working_days'] ?? 0) as int;
        final totalHoursRaw = monthlyData['total_hours_in_month'] ?? 0;
        final totalHours = (totalHoursRaw is num)
            ? totalHoursRaw.toDouble()
            : double.tryParse(totalHoursRaw.toString()) ?? 0.0;

        monthSummary = {
          'present_days': presentDays,
          'total_hours': totalHours,
        };
      }

      setState(() {
        _employeeData = employeeDetails;
        _departmentName = deptName;
        _todayAttendance = todayAttendance;
        _monthSummary = monthSummary;
        _unreadNotifications = 0; // Set to 0 since notifications service is commented out
        _profilePhotoUrl = fullPhotoUrl;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading data: ${e.toString()}')),
        );
      }
    }
  }

  Future<void> _markAttendance() async {
    try {
      // Show loading dialog
      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => const Center(child: CircularProgressIndicator()),
        );
      }

      // Get employee data for attendance marking
      final employeeName = _employeeData?['employee_name'] ?? 'Unknown';
      // Use employee_id as attendee_id (backend expects this)
      final employeeId = _employeeData?['employee_id']?.toString() ?? 
                        _employeeData?['_id']?.toString() ?? '';
      var employeeFrsId = _employeeData?['employee_frs_id']?.toString() ?? '';

      // Validate required fields
      if (employeeName.isEmpty || employeeName == 'Unknown') {
        throw Exception('Employee name is required');
      }
      if (employeeId.isEmpty) {
        throw Exception('Employee ID is required');
      }
      
      // IMPORTANT: The reports endpoint joins on subject_frs_id -> employee_frs_id
      // If employee_frs_id is missing, the attendance won't show in reports
      // For now, use employee_id as subject_frs_id if FRS ID is missing
      // This ensures the attendance can be matched in reports
      // Note: This assumes employee_id can be used as FRS ID, or the employee should have a proper FRS ID
      final subjectFrsId = employeeFrsId.isNotEmpty ? employeeFrsId : employeeId;

      // Create timestamp
      final now = DateTime.now();
      final timestamp = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

      // Determine entry type based on current attendance
      final hasAttendance = _todayAttendance?['has_attendance'] ?? false;
      final checkInTime = _todayAttendance?['check_in_time'];
      final checkOutTime = _todayAttendance?['check_out_time'];
      
      // If already checked in and not checked out, then check out
      // Otherwise, check in
      final entryType = (hasAttendance && checkInTime != null && checkOutTime == null) ? 'out' : 'in';

      // Mark manual attendance without selfie (for desktop compatibility)
      await _aadhaarService.markManualAttendance(
        subjectName: employeeName,
        subjectFrsId: subjectFrsId,
        attendeeType: 'employee',
        attendeeId: employeeId.toString(),
        selfieClickedTimestamp: timestamp,
        status: 'manual',
        entryType: entryType,
      );

      // Close loading dialog
      if (mounted) {
        Navigator.of(context).pop();
      }

      // Refresh data to show updated attendance
      await _fetchDashboardData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${entryType == 'in' ? 'Check-in' : 'Check-out'} marked successfully!'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      // Close loading dialog if open
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error marking attendance: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  String _getAttendanceButtonLabel() {
    if (_todayAttendance == null) return 'Check In';
    final hasAttendance = _todayAttendance!['has_attendance'] ?? false;
    final checkInTime = _todayAttendance!['check_in_time'];
    final checkOutTime = _todayAttendance!['check_out_time'];
    
    if (!hasAttendance || checkInTime == null) {
      return 'Check In';
    } else if (checkOutTime == null) {
      return 'Check Out';
    } else {
      return 'Already Completed';
    }
  }

  IconData _getAttendanceButtonIcon() {
    if (_todayAttendance == null) return Icons.login;
    final hasAttendance = _todayAttendance!['has_attendance'] ?? false;
    final checkInTime = _todayAttendance!['check_in_time'];
    final checkOutTime = _todayAttendance!['check_out_time'];
    
    if (!hasAttendance || checkInTime == null) {
      return Icons.login;
    } else if (checkOutTime == null) {
      return Icons.logout;
    } else {
      return Icons.check_circle;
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

  String _formatTime(dynamic timeValue) {
    if (timeValue == null) return 'N/A';
    try {
      // Values we construct are ISO-like 'YYYY-MM-DDTHH:MM:SS' in IST (no timezone),
      // so treat them as local time and format as HH:mm.
      final parsed = DateTime.parse(timeValue.toString());
      return '${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return timeValue.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final employeeName = _employeeData?['employee_name'] ?? 'User';
    final nameParts = employeeName.split(' ');
    final firstName = nameParts.isNotEmpty ? nameParts.first : employeeName;
    final lastName = nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '';
    final epfGpfNumber = _employeeData?['cpf_gpf_no_id'] ?? 'N/A';
    final initials = _getInitials(employeeName);
    final presentDays = _monthSummary?['present_days'] ?? 0;
    final totalHours = _monthSummary?['total_hours'] ?? 0.0;

    return RefreshIndicator(
      onRefresh: _fetchDashboardData,
      child: ListView(
        children: [
          // Enhanced Header with Gradient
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
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 35,
                      backgroundColor: Colors.white,
                      child: CircleAvatar(
                        radius: 33,
                        backgroundColor: Theme.of(context).colorScheme.surface,
                        backgroundImage: _profilePhotoUrl != null
                            ? (_profilePhotoUrl!.startsWith('data:image')
                                ? MemoryImage(
                                    base64Decode(
                                      _profilePhotoUrl!.split(',')[1],
                                    ),
                                  ) as ImageProvider
                                : NetworkImage(
                                    _profilePhotoUrl!,
                                    headers: {
                                      'Cache-Control': 'no-cache',
                                    },
                                  ))
                            : null,
                        child: _profilePhotoUrl == null
                            ? Text(
                                initials,
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Welcome,',
                            style: AppTextStyles.welcomeText(context).copyWith(
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            firstName,
                            style: AppTextStyles.welcomeText(context).copyWith(
                              color: Colors.white,
                            ),
                          ),
                          if (lastName.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              lastName,
                              style: AppTextStyles.welcomeText(context).copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ],
                          const SizedBox(height: 4),
                          Text(
                            '$epfGpfNumber • ${_departmentName ?? "N/A"}',
                            style: AppTextStyles.subtitle(context).copyWith(
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Attendance Status Card
          Builder(
            builder: (context) {
              final checkInTime = _todayAttendance?['check_in_time'];
              final checkOutTime = _todayAttendance?['check_out_time'];
              final hasAttendance = _todayAttendance?['has_attendance'] ?? false;
              
              return HomeCard(
                title: "Today's Attendance Status",
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Show current status with icons
                    if (hasAttendance && checkInTime != null)
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.green.withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.green.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(Icons.login, color: Colors.green, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Checked In',
                                    style: AppTextStyles.label(context),
                                  ),
                                  Text(
                                    _formatTime(checkInTime),
                                    style: AppTextStyles.value(context).copyWith(
                                      color: Colors.green,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (hasAttendance && checkOutTime != null)
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.orange.withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(Icons.logout, color: Colors.orange, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Checked Out',
                                    style: AppTextStyles.label(context),
                                  ),
                                  Text(
                                    _formatTime(checkOutTime),
                                    style: AppTextStyles.value(context).copyWith(
                                      color: Colors.orange,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),

          // This Month Stats
          HomeCard(
            title: 'This Month',
            child: Row(
              children: [
                Expanded(
                  child: _StatTile(
                    label: 'Present Days',
                    value: presentDays.toString(),
                    icon: Icons.calendar_today,
                    color: Colors.green,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatTile(
                    label: 'Total Hours',
                    value: '${totalHours.toStringAsFixed(1)}h',
                    icon: Icons.access_time,
                    color: Colors.blue,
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

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 6),
          Text(
            value,
            style: AppTextStyles.statValue(context).copyWith(color: color),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: AppTextStyles.label(context),
          ),
        ],
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _ActionChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {},
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

