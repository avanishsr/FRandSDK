import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';

import 'home_tab.dart';
import '../services/visitor_service.dart';
import '../utils/app_text_styles.dart';
import '../services/employee_service.dart';
import '../services/auth_service.dart';
import '../config/api_config.dart';

final DateFormat _visitorDateFormat = DateFormat('dd MMM yyyy');

/// Designations allowed to register new visitor passes (matched uppercase).
const Set<String> _kVisitorPassAllowedDesignations = {
  'ACCOUNTS OFFICER',
  'ADDITIONAL PERSONAL SECRETARY',
  'ADMINISTRATIVE OFFICER',
  'ASSISTANT ENGINEER',
  'ASSISTANT SECRETARY',
  'CHEMIST',
  'CHIEF ACCOUNTS OFFICER',
  'CHIEF ENGINEER',
  'DEPUTY CHIEF ENGINEER',
  'EXECUTIVE ENGINEER',
  'JOINT DIRECTOR PERSONNEL',
  'PERSONNEL OFFICER',
  'SENIOR ACCOUNTS OFFICER',
  'SENIOR CHEMIST',
  'SUPERINTENDING ENGINEER',
};

const String _kVisitorPassDeniedMessage =
    'You do not have the permission to initiate visitors pass. Please contact admin.';

class VisitorsTab extends StatefulWidget {
  const VisitorsTab({super.key});

  @override
  State<VisitorsTab> createState() => _VisitorsTabState();
}

class _VisitorsTabState extends State<VisitorsTab> {
  final VisitorService _visitorService = VisitorService();
  final EmployeeService _employeeService = EmployeeService();

  List<Map<String, dynamic>> _visitors = [];
  List<Map<String, dynamic>> _employees = [];
  bool _isLoading = true;
  bool _isDeleting = false;
  String? _errorMessage;
  String _activeTab = 'today';
  String? _currentRole;
  bool _visitorPassPermissionResolved = false;
  bool _canInitiateVisitorPass = false;

  @override
  void initState() {
    super.initState();
    _loadVisitors();
    _loadEmployees();
    _loadCurrentRole();
    _loadVisitorPassPermission();
  }

  Future<void> _loadVisitorPassPermission() async {
    try {
      final authService = AuthService();
      final userData = await authService.getUserData();
      final employeeId = userData?['user_reference_id']?.toString() ??
          userData?['userReferenceId']?.toString() ??
          userData?['userEmpId']?.toString();

      if (employeeId == null || employeeId.isEmpty) {
        if (!mounted) return;
        setState(() {
          _visitorPassPermissionResolved = true;
          _canInitiateVisitorPass = false;
        });
        return;
      }

      final details = await _employeeService.getEmployeeDetails(employeeId);
      String? desigName = details['designation_name']?.toString();
      if (desigName == null || desigName.trim().isEmpty) {
        if (details['designation_id'] != null) {
          desigName = await _employeeService.getDesignationName(details['designation_id'].toString());
        }
      }

      final normalized = (desigName ?? '').trim().toUpperCase();
      final allowed =
          normalized.isNotEmpty && _kVisitorPassAllowedDesignations.contains(normalized);

      if (!mounted) return;
      setState(() {
        _visitorPassPermissionResolved = true;
        _canInitiateVisitorPass = allowed;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _visitorPassPermissionResolved = true;
        _canInitiateVisitorPass = false;
      });
    }
  }

  void _showVisitorPassDenied() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(_kVisitorPassDeniedMessage)),
    );
  }

  Future<void> _loadCurrentRole() async {
    try {
      final role = await _visitorService.getCurrentRole();
      if (!mounted) return;
      setState(() {
        _currentRole = role;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _currentRole = null;
      });
    }
  }

  Future<void> _loadEmployees() async {
    try {
      final employees = await _employeeService.getEmployeeList();
      if (!mounted) return;
      setState(() {
        _employees = employees;
      });
    } catch (e) {
      // Silently fail - employees are optional
    }
  }

  Future<void> _loadVisitors() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final combined = <Map<String, dynamic>>[];
      final seenAppointments = <String>{};
      // Load both active and inactive to get COMPLETED and NO SHOW appointments
      final statuses = ['active', 'inactive'];

      for (final status in statuses) {
        List<Map<String, dynamic>> visitorsForStatus = [];
        try {
          visitorsForStatus = await _visitorService.getVisitors(status: status);
        } catch (e) {
          if (!e.toString().contains('404')) {
            rethrow;
          }
          continue;
        }

        for (final visitor in visitorsForStatus) {
          final appointmentKey = _appointmentIdFromVisitor(visitor);
          if (appointmentKey != null && seenAppointments.contains(appointmentKey)) {
            continue;
          }
          
          // Filter out soft-deleted appointments (appointment_status = "inactive")
          // but keep COMPLETED and NO SHOW appointments
          final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
          final appointmentStatus = appointment['appointment_status']?.toString().toLowerCase();
          
          // Skip soft-deleted appointments (inactive status means deleted)
          if (appointmentStatus == 'inactive') {
            continue;
          }
          
          if (appointmentKey != null) {
            seenAppointments.add(appointmentKey);
          }
          combined.add(visitor);
        }
      }

      if (!mounted) return;
      setState(() {
        _visitors = combined;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        final raw = e.toString();
        final sanitized = raw.contains('Unable to connect to server')
            ? 'Check your internet connection and try again.'
            : raw.replaceAll(RegExp(r'http[s]?://[^\s]+'), '').trim();
        _errorMessage = 'Error loading visitors: $sanitized';
      });
    }
  }

  String? _appointmentIdFromVisitor(Map<String, dynamic> visitor) {
    final latest = visitor['latestAppointment'];
    if (latest is Map && latest['_id'] != null) {
      return latest['_id'].toString();
    }
    final appointment = visitor['appointment'];
    if (appointment is Map && appointment['_id'] != null) {
      return appointment['_id'].toString();
    }
    return null;
  }

  String _bucketForVisitor(Map<String, dynamic> visitor) {
        final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
        final startDateStr = appointment['start_date'] ?? visitor['start_date'];
        if (startDateStr == null) {
      return 'today';
        }

        try {
          final startDate = DateTime.parse(startDateStr.toString());
      final startDay = DateTime(startDate.year, startDate.month, startDate.day);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      if (startDay.isAtSameMomentAs(today)) return 'today';
      if (startDay.isAfter(today)) return 'upcoming';
      return 'past';
    } catch (_) {
      return 'today';
    }
  }

  List<Map<String, dynamic>> get _filteredVisitors {
    final filtered = _visitors.where((visitor) => _bucketForVisitor(visitor) == _activeTab).toList();
    if (_activeTab == 'past') {
      filtered.sort((a, b) {
        final aDate = _extractStartDate(a);
        final bDate = _extractStartDate(b);
        if (aDate == null && bDate == null) return 0;
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        return bDate.compareTo(aDate);
      });
    }
    return filtered;
  }

  DateTime? _extractStartDate(Map<String, dynamic> visitor) {
    final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
    final startDateStr = appointment['start_date'] ?? visitor['start_date'];
    if (startDateStr == null) return null;
    try {
      return DateTime.parse(startDateStr.toString());
    } catch (_) {
      return null;
    }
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
            const Icon(Icons.error_outline, size: 56, color: Colors.redAccent),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                _errorMessage!,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadVisitors,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final filteredVisitors = _filteredVisitors;

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _loadVisitors,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 140),
            children: [
              _buildHeader(context),
              const SizedBox(height: 12),
              if (_visitors.isEmpty)
                _buildEmptyState(context)
              else if (filteredVisitors.isEmpty)
                _buildEmptyState(context, showNoMatch: true)
              else
                ...filteredVisitors.map(
                  (visitor) {
                    final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
                    final status = (appointment['appointment_status'] ?? 
                                 visitor['visitor_status'] ?? 
                                 'pending').toString();
                    final isApproved = status.toLowerCase() == 'approved';
                    final visitorId = visitor['_id']?.toString();
                    final visitorName = visitor['visitor_name']?.toString() ?? 'Visitor';
                    final hostName = visitor['host_employee_name'] ?? visitor['employee_name'] ?? '';
                    // Use backend-computed appointment_date string exactly as web frontend does
                    final appointmentDate = visitor['appointment_date']?.toString();

                    return _VisitorCard(
                      visitor: visitor,
                      isApproved: isApproved,
                      onView: () => _showVisitorDetails(visitor),
                      onDelete: _buildDeleteHandler(visitor),
                      onDownloadPass: isApproved && visitorId != null
                          ? () => _downloadVisitorPass(
                                visitorId,
                                visitorName,
                                hostName: hostName.isNotEmpty ? hostName : null,
                                appointmentDate: appointmentDate,
                              )
                          : null,
                    );
                  },
                ),
              const SizedBox(height: 80),
            ],
          ),
        ),
        // Only show FAB when there are visitors
        if (_visitors.isNotEmpty)
          Positioned(
            bottom: 24,
            right: 16,
            child: FloatingActionButton.extended(
              heroTag: "visitor_fab",
              onPressed: !_visitorPassPermissionResolved
                  ? null
                  : (_canInitiateVisitorPass ? _openAddVisitorSheet : _showVisitorPassDenied),
              backgroundColor: _visitorPassPermissionResolved && !_canInitiateVisitorPass
                  ? Colors.grey
                  : null,
              foregroundColor: _visitorPassPermissionResolved && !_canInitiateVisitorPass
                  ? Colors.white70
                  : null,
              icon: const Icon(Icons.add),
              label: const Text('Create Visitor Pass'),
            ),
          ),
        if (_isDeleting)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x55000000),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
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
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person_outline,
                      size: 24,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Visitors',
                          style: AppTextStyles.screenTitle(context).copyWith(
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'View and manage visitor appointments.',
                          style: AppTextStyles.subtitle(context).copyWith(
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                children: [
                  ChoiceChip(
                    label: const Text('Today'),
                    selected: _activeTab == 'today',
                    onSelected: (_) => _handleTabChange('today'),
                  ),
                  ChoiceChip(
                    label: const Text('Upcoming'),
                    selected: _activeTab == 'upcoming',
                    onSelected: (_) => _handleTabChange('upcoming'),
                  ),
                  ChoiceChip(
                    label: const Text('Past'),
                    selected: _activeTab == 'past',
                    onSelected: (_) => _handleTabChange('past'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleTabChange(String tab) {
    if (_activeTab == tab) return;
    setState(() {
      _activeTab = tab;
    });
  }

  VoidCallback? _buildDeleteHandler(Map<String, dynamic> visitor) {
    // The backend delete endpoint expects the appointment _id, not visitor _id
    final appointmentId = _resolveAppointmentId(visitor);
    if (appointmentId == null || appointmentId.isEmpty) return null;
    final visitorName = visitor['visitor_name']?.toString() ?? '';
    return () => _confirmDelete(appointmentId, visitorName);
  }

  String? _resolveAppointmentId(Map<String, dynamic> visitor) {
    // Try to get appointment _id from latestAppointment
    final latest = visitor['latestAppointment'];
    if (latest is Map) {
      final appointmentId = latest['_id']?.toString();
      if (appointmentId != null && appointmentId.isNotEmpty) return appointmentId;
    }

    // Try to get appointment _id from appointment
    final appointment = visitor['appointment'];
    if (appointment is Map) {
      final appointmentId = appointment['_id']?.toString();
      if (appointmentId != null && appointmentId.isNotEmpty) return appointmentId;
    }

    // Try to get appointment _id from appointments array
    final appointments = visitor['appointments'];
    if (appointments is List && appointments.isNotEmpty) {
      final first = appointments.first;
      if (first is Map) {
        final appointmentId = first['_id']?.toString();
        if (appointmentId != null && appointmentId.isNotEmpty) return appointmentId;
      }
    }

    // Fallback: if visitor._id is actually an appointment id (for backward compatibility)
    final directId = visitor['_id']?.toString();
    if (directId != null && directId.isNotEmpty) return directId;

    return null;
  }
  Widget _buildEmptyState(BuildContext context, {bool showNoMatch = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            showNoMatch ? Icons.search_off : Icons.person_outline,
            size: 64,
            color: Colors.grey,
          ),
          const SizedBox(height: 16),
          Text(
            showNoMatch ? 'No visitors match your filters' : 'No visitors registered yet',
            style: AppTextStyles.cardTitle(context),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            showNoMatch
                ? 'Try adjusting your search keywords or filters.'
                : 'Add your first visitor to get started.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMedium(context).copyWith(color: Colors.grey),
          ),
          if (!showNoMatch) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: !_visitorPassPermissionResolved
                  ? null
                  : (_canInitiateVisitorPass ? _openAddVisitorSheet : _showVisitorPassDenied),
              style: FilledButton.styleFrom(
                backgroundColor: _visitorPassPermissionResolved && !_canInitiateVisitorPass
                    ? Colors.grey
                    : null,
                foregroundColor: _visitorPassPermissionResolved && !_canInitiateVisitorPass
                    ? Colors.white
                    : null,
              ),
              icon: const Icon(Icons.add),
              label: const Text('Create Visitor Pass'),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openAddVisitorSheet() async {
    if (!_visitorPassPermissionResolved || !_canInitiateVisitorPass) {
      if (_visitorPassPermissionResolved && !_canInitiateVisitorPass) {
        _showVisitorPassDenied();
      }
      return;
    }

    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddVisitorSheet(
        visitorService: _visitorService,
        employeeService: _employeeService,
        employees: _employees,
      ),
    );

    if (added == true) {
      await _loadVisitors();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Visitor registered successfully')),
      );
    }
  }

  Future<void> _openEditVisitorSheet(Map<String, dynamic> visitor) async {
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddVisitorSheet(
        visitorService: _visitorService,
        employeeService: _employeeService,
        employees: _employees,
        visitor: visitor,
      ),
    );

    if (updated == true) {
      await _loadVisitors();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Visitor updated successfully')),
      );
    }
  }

  Future<void> _confirmDelete(String appointmentId, String visitorName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Appointment'),
        content: Text('Are you sure you want to delete the appointment for $visitorName? This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      setState(() => _isDeleting = true);
      await _visitorService.deleteVisitor(appointmentId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Appointment for $visitorName deleted')),
      );
      await _loadVisitors();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to delete appointment: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isDeleting = false);
      }
    }
  }

  Future<void> _showVisitorDetails(Map<String, dynamic> visitor) async {
    // The backend getVisitorById endpoint expects an appointment ID, not visitor ID
    final appointmentId = _resolveAppointmentId(visitor);
    
    if (appointmentId == null || appointmentId.isEmpty) {
      // If no appointment ID found, show cached details
      if (!mounted) return;
      _presentVisitorDetails(visitor);
      return;
    }

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    Map<String, dynamic> resolvedVisitor = Map<String, dynamic>.from(visitor);

    try {
      // Pass appointment ID to getVisitorById (backend expects appointment ID)
      final fullVisitor = await _visitorService.getVisitorById(appointmentId);
      resolvedVisitor.addAll(fullVisitor);
      resolvedVisitor['latestAppointment'] =
          fullVisitor['latestAppointment'] ??
              fullVisitor['appointment'] ??
              visitor['latestAppointment'] ??
              visitor['appointment'];
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Showing cached details. Unable to fetch full data: $e')),
        );
      }
    } finally {
      if (mounted) {
        Navigator.of(context).pop(); // close loader
      }
    }

    if (!mounted) return;
    _presentVisitorDetails(resolvedVisitor);
  }

  bool _canCurrentUserApproveStatus(String rawStatus) {
    final status = rawStatus.trim();
    if (status.isEmpty) return false;

    final role = (_currentRole ?? '').trim();
    if (role.isEmpty) return false;

    final lowerStatus = status.toLowerCase();
    final lowerRole = role.toLowerCase();
    final isSuperAdmin =
        lowerRole == 'super admin' || lowerRole == 'superadmin';
    final isCisf = lowerRole == 'cisf';
    final isEmp = lowerRole == 'employee';

    // Final states – no one should approve
    if (lowerStatus == 'approved' ||
        lowerStatus == 'rejected' ||
        lowerStatus == 'approval rejected by host') {
      return false;
    }

    // Mirror web rules from ViewVisitor.jsx:
    // - CISF cannot act when status is in these states
    if (isCisf &&
        (lowerStatus == 'awaiting 1st stage approval' ||
            lowerStatus == 'documents pending' ||
            lowerStatus == 'approved by cisf' ||
            lowerStatus == 'approval rejected by cisf')) {
      return false;
    }

    // - Super Admin cannot approve while documents are still pending
    if (isSuperAdmin && lowerStatus == 'documents pending') {
      return false;
    }

    // - Host/Employee cannot approve when documents are pending
    //   or when they have already approved.
    if (isEmp &&
        (lowerStatus == 'documents pending' ||
            lowerStatus == 'approved by host')) {
      return false;
    }

    // Otherwise, if the user is one of the approver roles, allow approve.
    return isSuperAdmin || isCisf || isEmp;
  }

  void _presentVisitorDetails(Map<String, dynamic> visitor) {
    final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
    final status = (appointment['appointment_status'] ?? 
                   visitor['visitor_status'] ??
                   'Pending').toString();
    //final canApprove = status == 'Awaiting 1st Stage Approval' || 
                      // status == 'Documents Pending' ||
                      // status.toLowerCase().contains('pending');

    final canApprove = _canCurrentUserApproveStatus(status);  
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, controller) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: ListView(
            controller: controller,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Visitor Details',
                      style: AppTextStyles.screenTitle(context),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  Chip(
                    label: Text(status),
                    backgroundColor: _statusColor(status),
                  ),
                ],
              ),
              // Show rejection reason if visitor/appointment is rejected
              if ((status.toLowerCase().contains('reject') || 
                   status.toLowerCase().contains('rejected')) &&
                  (appointment['rejection_reason'] != null || 
                   visitor['rejection_reason'] != null)) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.info_outline, color: Colors.red, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'Rejection Reason',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        appointment['rejection_reason']?.toString() ?? 
                        visitor['rejection_reason']?.toString() ?? '',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.red.shade900,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              _DetailRow('Visitor ID', visitor['visitor_id'] ?? 'N/A'),
              _DetailRow('Visitor Name', visitor['visitor_name'] ?? 'N/A'),
              _DetailRow('Mobile Number', visitor['phone_no'] ?? 'N/A'),
              _DetailRow('Aadhaar Number', _formatAadhaar(visitor['aadhaar_number'])),
              _DetailRow('Email', visitor['email'] ?? '—'),
              _DetailRow('Purpose of Visit', appointment['purpose_of_visit'] ?? visitor['purpose_of_visit'] ?? '—'),
              _DetailRow('Start Date', _formatDate(appointment['start_date'])),
              _DetailRow('Expiry Date', _formatDate(appointment['expiry_date'])),
              _DetailRow('Host Employee', appointment['temp_emp_name'] ?? visitor['employee_name'] ?? '—'),
              _DetailRow('Created On', _formatDate(visitor['created_at'])),
              
              // Documents Section
              const SizedBox(height: 24),
              Text(
                'Documents',
                style: AppTextStyles.cardTitle(context),
              ),
              const SizedBox(height: 12),
              
              // Aadhaar Photo
              if (visitor['visitor_aadhaar_photo_url'] != null || visitor['visitor_aadhar_photo_url'] != null)
                _DocumentSection(
                  title: 'Aadhaar Photo',
                  imageUrl: visitor['visitor_aadhar_photo_url'] ?? visitor['visitor_aadhaar_photo_url'],
                ),
              
              // Selfie Photo
              if (visitor['visitor_selfie_photo_url'] != null)
                _DocumentSection(
                  title: 'Selfie Photo',
                  imageUrl: visitor['visitor_selfie_photo_url'],
                ),
              
              // Vehicle RC Book
              if (visitor['vehicleMaster'] != null && visitor['vehicleMaster']['vehicle_rc_book'] != null)
                _DocumentSection(
                  title: 'Vehicle RC Book',
                  imageUrl: visitor['vehicle_rc_book_photo_url'] ?? 
                           (visitor['vehicleMaster']['vehicle_rc_book'] is String && 
                            visitor['vehicleMaster']['vehicle_rc_book'].toString().startsWith('http')
                            ? visitor['vehicleMaster']['vehicle_rc_book']
                            : null),
                ),
              
              // Driver DL Photo
              if (visitor['vehicleMaster'] != null && visitor['vehicleMaster']['vehicle_driver_DL_photo'] != null)
                _DocumentSection(
                  title: 'Driver DL Photo',
                  imageUrl: visitor['vehicle_driver_dl_photo_url'] ?? 
                           (visitor['vehicleMaster']['vehicle_driver_DL_photo'] is String && 
                            visitor['vehicleMaster']['vehicle_driver_DL_photo'].toString().startsWith('http')
                            ? visitor['vehicleMaster']['vehicle_driver_DL_photo']
                            : null),
                ),
              
              // Items/Appliances
              if (visitor['items'] != null && visitor['items']['items'] != null)
                _ItemsSection(items: visitor['items']['items']),
              
              const SizedBox(height: 24),
              
              // Approve/Reject Buttons
              if (canApprove && 
                  status != 'Approved' && 
                  status != 'Rejected' && 
                  !status.toLowerCase().contains('rejected'))
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _handleApprove(visitor, ctx),
                        icon: const Icon(Icons.check_circle),
                        label: const Text('Approve'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _handleReject(visitor, ctx),
                        icon: const Icon(Icons.cancel),
                        label: const Text('Reject'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Close'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleApprove(Map<String, dynamic> visitor, BuildContext ctx) async {
    final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
    // Backend expects visitorId, not appointmentId
    final visitorId = visitor['_id']?.toString() ?? visitor['visitor_id']?.toString();
    
    if (visitorId == null || visitorId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to find visitor ID')),
      );
      return;
    }
    
    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Approve Visitor'),
        content: const Text('Are you sure you want to approve this visitor?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    
    if (confirmed != true) return;
    
    try {
      // Show loading
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );
      
      await _visitorService.approveVisitor(
        visitorId: visitorId,
        purposeOfVisit: appointment['purpose_of_visit']?.toString(),
        startDate: appointment['start_date']?.toString(),
        expiryDate: appointment['expiry_date']?.toString(),
      );
      
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading
      Navigator.of(ctx).pop(); // Close details sheet
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Visitor approved successfully')),
      );
      
      await _loadVisitors();
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to approve visitor: $e')),
      );
    }
  }

  Future<void> _downloadVisitorPass(String visitorId, String visitorName, {String? hostName, String? appointmentDate}) async {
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
                  Text('Downloading visitor pass...'),
                ],
              ),
            ),
          ),
        ),
      );

      final filePath = await _visitorService.downloadVisitorPass(
        visitorId,
        visitorName,
        hostName: hostName,
        appointmentDate: appointmentDate,
      );
      
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading dialog

      final fileName = filePath.split(RegExp(r'[\\/]')).last;
      final folderPath = filePath.replaceFirst(RegExp(r'[\\/]'+RegExp.escape(fileName)+r'$'), '');

      // Show info + open the PDF so user can Save/Share from their viewer
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Visitor pass downloaded: $fileName\nFolder: $folderPath'),
        ),
      );

      await OpenFilex.open(filePath);
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading dialog if still open
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to download visitor pass: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _handleReject(Map<String, dynamic> visitor, BuildContext ctx) async {
    final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
    // Backend expects visitorId, not appointmentId
    final visitorId = visitor['_id']?.toString() ?? visitor['visitor_id']?.toString();
    
    if (visitorId == null || visitorId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to find visitor ID')),
      );
      return;
    }
    
    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Reject Visitor'),
        content: const Text('Are you sure you want to reject this visitor?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    
    if (confirmed != true) return;
    
    try {
      // Show loading
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );
      
      await _visitorService.rejectVisitor(
        visitorId: visitorId,
        purposeOfVisit: appointment['purpose_of_visit']?.toString(),
        startDate: appointment['start_date']?.toString(),
        expiryDate: appointment['expiry_date']?.toString(),
      );
      
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading
      Navigator.of(ctx).pop(); // Close details sheet
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Visitor rejected successfully')),
      );
      
      await _loadVisitors();
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to reject visitor: $e')),
      );
    }
  }
}

class _VisitorCard extends StatelessWidget {
  final Map<String, dynamic> visitor;
  final VoidCallback onView;
  final VoidCallback? onDelete;
  final VoidCallback? onDownloadPass;
  final bool isApproved;

  const _VisitorCard({
    required this.visitor,
    required this.onView,
    required this.isApproved,
    this.onDelete,
    this.onDownloadPass,
  });

  @override
  Widget build(BuildContext context) {
    final visitorName = visitor['visitor_name'] ?? 'Unknown';
    final phoneNo = visitor['phone_no'] ?? '—';
    final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
    final purpose = appointment['purpose_of_visit'] ?? visitor['purpose_of_visit'] ?? '—';
    final status = (appointment['appointment_status'] ?? 
                   visitor['visitor_status'] ?? 
                   'pending').toString();
    final visitorId = visitor['visitor_id'] ?? '';
    final hostName = visitor['host_employee_name'] ?? visitor['employee_name'] ?? '—';
    final hostPhone = visitor['host_phone_number'] ?? '—';
    final hostDepartment = visitor['host_department_name'] ?? visitor['department_name'];

    return HomeCard(
      title: visitorName,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (visitorId.isNotEmpty)
            Text(
              'ID: $visitorId',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                label: Text(status),
                backgroundColor: _statusColor(status),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _InfoRow(
            label: 'Mobile',
            value: phoneNo,
            icon: Icons.phone_outlined,
          ),
          _InfoRow(
            label: 'Purpose',
            value: purpose,
            icon: Icons.description_outlined,
          ),
          if (hostName != '—')
            _InfoRow(
              label: 'Host',
              value: hostDepartment != null && hostDepartment.toString().isNotEmpty
                  ? '$hostName • $hostDepartment'
                  : hostName,
              icon: Icons.badge_outlined,
            ),
          if (hostPhone != '—')
            _InfoRow(
              label: 'Host Phone',
              value: hostPhone,
              icon: Icons.phone,
          ),
          if (appointment['start_date'] != null) ...[
            _InfoRow(
              label: 'Visit Date',
              value: _formatDate(appointment['start_date']),
              icon: Icons.calendar_today,
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: onView,
                    icon: const Icon(Icons.info_outline),
                    label: const Text(
                      'Details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              if (onDelete != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Delete',
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_forever, color: Colors.red),
                ),
              ],
            ],
          ),
          if (isApproved && onDownloadPass != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: FilledButton.icon(
                onPressed: onDownloadPass,
                icon: const Icon(Icons.description),
                label: const Text(
                  'Download Pass',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class AddVisitorSheet extends StatefulWidget {
  final VisitorService visitorService;
  final EmployeeService employeeService;
  final List<Map<String, dynamic>> employees;
  final Map<String, dynamic>? visitor;

  const AddVisitorSheet({
    super.key,
    required this.visitorService,
    required this.employeeService,
    required this.employees,
    this.visitor,
  });

  @override
  State<AddVisitorSheet> createState() => _AddVisitorSheetState();
}

class _AddVisitorSheetState extends State<AddVisitorSheet> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _visitorNameController = TextEditingController();
  final TextEditingController _phoneNoController = TextEditingController();
  final TextEditingController _aadhaarNumberController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _purposeController = TextEditingController();
  final TextEditingController _startDateController = TextEditingController();
  final TextEditingController _expiryDateController = TextEditingController();
  final TextEditingController _entryTimeController = TextEditingController();
  final TextEditingController _exitTimeController = TextEditingController();
  final TextEditingController _hostEmployeeController = TextEditingController();

  DateTime? _startDate;
  DateTime? _expiryDate;
  TimeOfDay? _entryTime;
  TimeOfDay? _exitTime;
  File? _aadhaarPhoto;
  File? _selfiePhoto;
  String? _selectedEmployeeId;
  bool _isSubmitting = false;

  // Additional visitors for bulk registration (same appointment details)
  final List<Map<String, String>> _extraVisitors = [];

  bool get _isEditing => widget.visitor != null;

  @override
  void initState() {
    super.initState();
    // Initialize default times
    _entryTime = const TimeOfDay(hour: 9, minute: 0);
    _exitTime = const TimeOfDay(hour: 17, minute: 0);
    _entryTimeController.text = _formatTime(_entryTime!);
    _exitTimeController.text = _formatTime(_exitTime!);
    
    // Set logged-in employee as default host
    _setDefaultHostEmployee();
    
    if (_isEditing && widget.visitor != null) {
      _loadVisitorData(widget.visitor!);
    }
  }
  
  Future<void> _setDefaultHostEmployee() async {
    try {
      final authService = AuthService();
      final userData = await authService.getUserData();
      final userReferenceId = userData?['user_reference_id']?.toString() ??
          userData?['userReferenceId']?.toString() ??
          userData?['userEmpId']?.toString();
      
      if (userReferenceId != null && userReferenceId.isNotEmpty) {
        // Try to find the employee in the list by various identifiers
        for (final emp in widget.employees) {
          final empId = _employeeIdentifier(emp);
          final empDbId = emp['_id']?.toString();
          
          // Match by employee_id, _id, or user_reference_id
          if (empId == userReferenceId || 
              empDbId == userReferenceId ||
              emp['employee_id']?.toString() == userReferenceId) {
            setState(() {
              _selectedEmployeeId = empId ?? empDbId;
              _hostEmployeeController.text = emp['employee_name'] ?? '';
            });
            return;
          }
        }
        
        // If not found in list, try to get employee details and use the ID
        try {
          final employeeDetails = await widget.employeeService.getEmployeeDetails(userReferenceId);
          final employeeId = employeeDetails['employee_id']?.toString() ?? userReferenceId;
          
          // Try to find by employee_id in the list
          for (final emp in widget.employees) {
            if (emp['employee_id']?.toString() == employeeId ||
                _employeeIdentifier(emp) == employeeId) {
              setState(() {
                _selectedEmployeeId = _employeeIdentifier(emp) ?? emp['_id']?.toString();
                _hostEmployeeController.text = emp['employee_name'] ?? employeeDetails['employee_name'] ?? '';
              });
              return;
            }
          }
          
          // If still not found, set the employee_id directly
          setState(() {
            _selectedEmployeeId = employeeId;
            _hostEmployeeController.text = employeeDetails['employee_name'] ?? '';
          });
        } catch (e) {
          // If employee details fetch fails, just use the reference ID
          setState(() {
            _selectedEmployeeId = userReferenceId;
          });
        }
      }
    } catch (e) {
      // Silently fail - user can still select manually
      print('Failed to set default host employee: $e');
    }
  }
  
  String _formatTime(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  void _loadVisitorData(Map<String, dynamic> visitor) {
    final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
    
    _visitorNameController.text = visitor['visitor_name'] ?? '';
    _phoneNoController.text = visitor['phone_no'] ?? '';
    _aadhaarNumberController.text = visitor['aadhaar_number'] ?? '';
    _emailController.text = visitor['email'] ?? '';
    _purposeController.text = appointment['purpose_of_visit'] ?? visitor['purpose_of_visit'] ?? '';
    _hostEmployeeController.text = appointment['temp_emp_name'] ?? visitor['employee_name'] ?? '';
    _selectedEmployeeId = _normalizeEmployeeIdValue(
      appointment['host_Emp_id'] ??
          visitor['host_Emp_id'] ??
          appointment['temp_emp_id'] ??
          visitor['temp_emp_id'],
    );
    
    if (appointment['start_date'] != null) {
      try {
        _startDate = DateTime.parse(appointment['start_date'].toString());
        _startDateController.text = _visitorDateFormat.format(_startDate!);
        // Extract time from start_date
        _entryTime = TimeOfDay.fromDateTime(_startDate!);
        _entryTimeController.text = _formatTime(_entryTime!);
      } catch (e) {
        // Ignore parse errors
      }
    }
    
    if (appointment['expiry_date'] != null) {
      try {
        _expiryDate = DateTime.parse(appointment['expiry_date'].toString());
        _expiryDateController.text = _visitorDateFormat.format(_expiryDate!);
        // Extract time from expiry_date
        _exitTime = TimeOfDay.fromDateTime(_expiryDate!);
        _exitTimeController.text = _formatTime(_exitTime!);
      } catch (e) {
        // Ignore parse errors
      }
    }
    
    // Load times from entry_time and exit_time fields if available
    if (appointment['entry_time'] != null) {
      try {
        final timeStr = appointment['entry_time'].toString();
        final parts = timeStr.split(':');
        if (parts.length >= 2) {
          _entryTime = TimeOfDay(
            hour: int.parse(parts[0]),
            minute: int.parse(parts[1]),
          );
          _entryTimeController.text = _formatTime(_entryTime!);
        }
      } catch (e) {
        // Ignore parse errors
      }
    }
    
    if (appointment['exit_time'] != null) {
      try {
        final timeStr = appointment['exit_time'].toString();
        final parts = timeStr.split(':');
        if (parts.length >= 2) {
          _exitTime = TimeOfDay(
            hour: int.parse(parts[0]),
            minute: int.parse(parts[1]),
          );
          _exitTimeController.text = _formatTime(_exitTime!);
        }
      } catch (e) {
        // Ignore parse errors
      }
    }
    
    // Set defaults if times are not set
    if (_entryTime == null) {
      _entryTime = const TimeOfDay(hour: 9, minute: 0);
      _entryTimeController.text = _formatTime(_entryTime!);
    }
    if (_exitTime == null) {
      _exitTime = const TimeOfDay(hour: 17, minute: 0);
      _exitTimeController.text = _formatTime(_exitTime!);
    }
  }

  @override
  void dispose() {
    _visitorNameController.dispose();
    _phoneNoController.dispose();
    _aadhaarNumberController.dispose();
    _emailController.dispose();
    _purposeController.dispose();
    _startDateController.dispose();
    _expiryDateController.dispose();
    _entryTimeController.dispose();
    _exitTimeController.dispose();
    _hostEmployeeController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({
    required TextEditingController controller,
    required ValueChanged<DateTime> onSelected,
    DateTime? initialDate,
    DateTime? firstDate,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate ?? DateTime.now(),
      firstDate: firstDate ?? DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        onSelected(picked);
        controller.text = _visitorDateFormat.format(picked);
      });
    }
  }

  DateTime _applyTimeToDate(DateTime date, TimeOfDay? time) {
    final hour = time?.hour ?? 9;
    final minute = time?.minute ?? 0;
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  void _setStartDateFromPicker(DateTime date) {
    final entryTime = _entryTime ?? const TimeOfDay(hour: 9, minute: 0);
    _startDate = _applyTimeToDate(date, entryTime);
    _startDateController.text = _visitorDateFormat.format(_startDate!);
    
    // Update expiry date if needed
    if (_expiryDate == null || !_expiryDate!.isAfter(_startDate!)) {
      final exitTime = _exitTime ?? const TimeOfDay(hour: 17, minute: 0);
      _expiryDate = _applyTimeToDate(date, exitTime);
      // If same day, ensure exit time is after entry time
      if (_expiryDate!.isAtSameMomentAs(_startDate!) || !_expiryDate!.isAfter(_startDate!)) {
        _expiryDate = _startDate!.add(const Duration(hours: 8));
      }
      Future.microtask(() {
        if (_expiryDate != null) {
          _expiryDateController.text = _visitorDateFormat.format(_expiryDate!);
        }
      });
    }
  }

  void _setEndDateFromPicker(DateTime date) {
    final exitTime = _exitTime ?? const TimeOfDay(hour: 17, minute: 0);
    final normalized = _applyTimeToDate(date, exitTime);
    
    if (_startDate != null && !normalized.isAfter(_startDate!)) {
      // If end date/time is not after start, adjust it
      _expiryDate = _startDate!.add(const Duration(hours: 8));
    } else {
      _expiryDate = normalized;
    }
    
    _expiryDateController.text = _visitorDateFormat.format(_expiryDate!);
  }
  
  Future<void> _pickTime({
    required TextEditingController controller,
    required ValueChanged<TimeOfDay> onSelected,
    TimeOfDay? initialTime,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null) {
      setState(() {
        onSelected(picked);
        controller.text = _formatTime(picked);
        // Update the date with new time
        if (controller == _entryTimeController && _startDate != null) {
          _startDate = _applyTimeToDate(_startDate!, picked);
          _startDateController.text = _visitorDateFormat.format(_startDate!);
        } else if (controller == _exitTimeController && _expiryDate != null) {
          _expiryDate = _applyTimeToDate(_expiryDate!, picked);
          _expiryDateController.text = _visitorDateFormat.format(_expiryDate!);
        }
      });
    }
  }

  Future<void> _pickImage(ImageSource source, {required ValueChanged<File> onPicked}) async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: source, imageQuality: 85);
      if (image != null) {
        final originalFile = File(image.path);
        
        // Check if file exists
        if (!await originalFile.exists()) {
          _showSnack('Selected image no longer exists. Please try again.');
          return;
        }

        // Copy file to permanent location
        final tempDir = await getTemporaryDirectory();
        final fileName = image.path.split(RegExp(r'[\\/]')).last;
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final extension = fileName.split('.').last;
        final copiedFile = File('${tempDir.path}/${timestamp}_${fileName.split('.').first}.$extension');
        
        await originalFile.copy(copiedFile.path);
        
        // Verify copy was successful
        if (await copiedFile.exists()) {
          setState(() {
            onPicked(copiedFile);
          });
        } else {
          _showSnack('Failed to save image. Please try again.');
        }
      }
    } catch (e) {
      _showSnack('Failed to pick image: $e');
    }
  }

  Future<void> _pickFile({required ValueChanged<File> onPicked}) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      
      if (result != null && result.files.single.path != null) {
        final originalFile = File(result.files.single.path!);
        
        // Check if file exists
        if (!await originalFile.exists()) {
          _showSnack('Selected file no longer exists. Please try again.');
          return;
        }

        // Copy file to permanent location
        final tempDir = await getTemporaryDirectory();
        final fileName = originalFile.path.split(RegExp(r'[\\/]')).last;
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final copiedFile = File('${tempDir.path}/${timestamp}_$fileName');
        
        await originalFile.copy(copiedFile.path);
        
        // Verify copy was successful
        if (await copiedFile.exists()) {
          setState(() {
            onPicked(copiedFile);
          });
        } else {
          _showSnack('Failed to save file. Please try again.');
        }
      }
    } catch (e) {
      _showSnack('Failed to pick file: $e');
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _fileLabel(File? file) {
    if (file == null) return 'No file selected';
    return file.path.split(RegExp(r'[\\/]')).last;
  }

  String? _employeeIdentifier(Map<String, dynamic> employee) {
    final possibleKeys = [
      'employee_id',
      'employeeId',
      'employee_code',
      'emp_code',
    ];
    for (final key in possibleKeys) {
      final value = employee[key];
      if (value != null) {
        final str = value.toString().trim();
        if (str.isNotEmpty) return str;
      }
    }
    final dbId = employee['_id']?.toString().trim();
    return (dbId != null && dbId.isNotEmpty) ? dbId : null;
  }

  String? _normalizeEmployeeIdValue(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final aadhaar = _aadhaarNumberController.text.trim();
    final phone = _phoneNoController.text.trim();

    // Basic validation for extra visitors (only for create flow)
    if (!_isEditing) {
      for (var i = 0; i < _extraVisitors.length; i++) {
        final v = _extraVisitors[i];
        final name = (v['visitor_name'] ?? '').trim();
        final vPhone = (v['phone_no'] ?? '').trim();
        final vAadhaar = (v['aadhaar_number'] ?? '').trim();

        if (name.isEmpty || vPhone.isEmpty || vAadhaar.isEmpty) {
          _showSnack(
              'Please fill name, mobile and Aadhaar for visitor ${i + 2}.');
          setState(() => _isSubmitting = false);
          return;
        }
        if (vPhone.length != 10 || int.tryParse(vPhone) == null) {
          _showSnack(
              'Enter a valid 10-digit mobile number for visitor ${i + 2}.');
          setState(() => _isSubmitting = false);
          return;
        }
        if (vAadhaar.length != 12 || int.tryParse(vAadhaar) == null) {
          _showSnack(
              'Enter a valid 12-digit Aadhaar number for visitor ${i + 2}.');
          setState(() => _isSubmitting = false);
          return;
        }
      }
    }

    try {
    // Build main visitor object - only include email if not empty
    final mainVisitor = <String, dynamic>{
      'visitor_name': _visitorNameController.text.trim(),
      'phone_no': phone,
      'aadhaar_number': aadhaar,
    };

    final email = _emailController.text.trim();
    if (email.isNotEmpty) {
      mainVisitor['email'] = email;
    }

    // Build visitors list (main + any extra visitors for create flow)
    final visitorsList = <Map<String, dynamic>>[mainVisitor];
    if (!_isEditing) {
      for (final v in _extraVisitors) {
        final extra = <String, dynamic>{
          'visitor_name': (v['visitor_name'] ?? '').trim(),
          'phone_no': (v['phone_no'] ?? '').trim(),
          'aadhaar_number': (v['aadhaar_number'] ?? '').trim(),
        };
        final vEmail = (v['email'] ?? '').trim();
        if (vEmail.isNotEmpty) {
          extra['email'] = vEmail;
        }
        visitorsList.add(extra);
      }
    }

    // Combine dates with times
    DateTime? startDateTime;
    DateTime? expiryDateTime;
    
    if (_startDate != null) {
      final entryTime = _entryTime ?? const TimeOfDay(hour: 9, minute: 0);
      startDateTime = _applyTimeToDate(_startDate!, entryTime);
    }
    
    if (_expiryDate != null) {
      final exitTime = _exitTime ?? const TimeOfDay(hour: 17, minute: 0);
      expiryDateTime = _applyTimeToDate(_expiryDate!, exitTime);
    }
    
    final payload = <String, dynamic>{
      'visitors': visitorsList,
      'purpose_of_visit': _purposeController.text.trim(),
      'start_date': startDateTime?.toIso8601String(),
      'expiry_date': expiryDateTime?.toIso8601String(),
    };
    
    // Add entry_time and exit_time as separate fields (HH:mm format)
    if (_entryTime != null) {
      payload['entry_time'] = _formatTime(_entryTime!);
    }
    if (_exitTime != null) {
      payload['exit_time'] = _formatTime(_exitTime!);
    }
    
    // Add host_Emp_id (required field)
    if (_selectedEmployeeId == null || _selectedEmployeeId!.isEmpty) {
      _showSnack('Host employee is required');
      setState(() => _isSubmitting = false);
      return;
    }
    payload['host_Emp_id'] = _selectedEmployeeId;

    // Remove null/empty values only from top-level (not from visitor object)
    payload.removeWhere((key, value) => value == null || (value is String && value.isEmpty));

      if (_isEditing && widget.visitor?['_id'] != null) {
        // Update visitor
        await widget.visitorService.updateVisitor(
          id: widget.visitor!['_id'].toString(),
          visitorData: payload,
          aadhaarPhoto: _aadhaarPhoto,
          selfiePhoto: _selfiePhoto,
        );
      } else {
        // Create visitor
        await widget.visitorService.createVisitor(
          visitorData: payload,
          aadhaarPhoto: _aadhaarPhoto,
          selfiePhoto: _selfiePhoto,
        );
      }
      
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on DuplicateVisitorException catch (e) {
      // Aadhaar already exists for a visitor – follow web flow and
      // create a NEW appointment for the existing visitor using
      // the details entered in this form.
      final created = await _createAppointmentForExistingVisitor(e.visitor);
      if (!mounted) return;
      if (created) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed to ${_isEditing ? 'update' : 'create'} visitor: $e');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<bool> _createAppointmentForExistingVisitor(
    Map<String, dynamic> visitor,
  ) async {
    Map<String, dynamic>? latestAppointment;

    if (visitor['latestAppointment'] is Map) {
      latestAppointment =
          Map<String, dynamic>.from(visitor['latestAppointment'] as Map);
    } else if (visitor['appointment'] is Map) {
      latestAppointment =
          Map<String, dynamic>.from(visitor['appointment'] as Map);
    } else if (visitor['appointments'] is List &&
        (visitor['appointments'] as List).isNotEmpty &&
        (visitor['appointments'] as List).first is Map) {
      latestAppointment = Map<String, dynamic>.from(
        (visitor['appointments'] as List).first as Map,
      );
    }

    String? appointmentId = latestAppointment?['_id']?.toString();

    // Fallback for duplicate-visitor error payload (uses appointment_id)
    appointmentId ??= visitor['appointment_id']?.toString();

    if (appointmentId == null || appointmentId.isEmpty) {
      _showSnack(
        'Visitor already exists but no appointment reference was found. Please contact your administrator.',
      );
      return false;
    }

    String? hostId = _selectedEmployeeId;
    if (hostId == null || hostId.isEmpty) {
      hostId = _normalizeEmployeeIdValue(
        latestAppointment?['host_Emp_id'] ??
            visitor['host_Emp_id'] ??
            latestAppointment?['temp_emp_id'] ??
            visitor['temp_emp_id'],
      );
    }

    // If still no host ID, try to get logged-in employee
    if (hostId == null || hostId.isEmpty) {
      try {
        final authService = AuthService();
        final userData = await authService.getUserData();
        final userReferenceId = userData?['user_reference_id']?.toString() ??
            userData?['userReferenceId']?.toString() ??
            userData?['userEmpId']?.toString();
        
        if (userReferenceId != null && userReferenceId.isNotEmpty) {
          try {
            final employeeDetails = await widget.employeeService.getEmployeeDetails(userReferenceId);
            hostId = employeeDetails['employee_id']?.toString() ?? userReferenceId;
          } catch (e) {
            hostId = userReferenceId;
          }
        }
      } catch (e) {
        // Ignore errors
      }
    }

    if (hostId == null || hostId.isEmpty) {
      _showSnack('Host employee is required. Please select a host employee.');
      return false;
    }

    // Combine dates with times
    DateTime? startDateTime;
    DateTime? expiryDateTime;
    
    if (_startDate != null) {
      final entryTime = _entryTime ?? const TimeOfDay(hour: 9, minute: 0);
      startDateTime = _applyTimeToDate(_startDate!, entryTime);
    }
    
    if (_expiryDate != null) {
      final exitTime = _exitTime ?? const TimeOfDay(hour: 17, minute: 0);
      expiryDateTime = _applyTimeToDate(_expiryDate!, exitTime);
    }
    
    final appointmentPayload = <String, dynamic>{
      'purpose_of_visit': _purposeController.text.trim(),
      'start_date': startDateTime?.toIso8601String(),
      'expiry_date': expiryDateTime?.toIso8601String(),
      'host_Emp_id': hostId,
    };
    
    // Add entry_time and exit_time as separate fields (HH:mm format)
    if (_entryTime != null) {
      appointmentPayload['entry_time'] = _formatTime(_entryTime!);
    }
    if (_exitTime != null) {
      appointmentPayload['exit_time'] = _formatTime(_exitTime!);
    }
    
    appointmentPayload.removeWhere(
      (key, value) => value == null || (value is String && value.isEmpty),
    );

    try {
      await widget.visitorService.createVisitorAppointment(
        appointmentId: appointmentId,
        appointmentData: appointmentPayload,
      );
      // Backend already sets the new appointment to “Awaiting 1st Stage Approval”.
      // Skipping the extra “Documents Pending” state keeps existing visitors on the
      // same approval path as the web frontend (documents are already on file).
      return true;
    } catch (e) {
      _showSnack('Failed to create appointment: $e');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final bottomInset = mediaQuery.viewInsets.bottom;
    final bottomPadding = mediaQuery.padding.bottom;

    return SafeArea(
      top: false,
      left: false,
      right: false,
      bottom: true,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 12,
            bottom: (bottomInset > 0 ? bottomInset : bottomPadding) + 16,
          ),
          child: Form(
          key: _formKey,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEditing ? 'Edit Visitor' : 'Register Visitor',
                        style: AppTextStyles.screenTitle(context),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Fill in the visitor details below',
                  style: AppTextStyles.bodyMedium(context).copyWith(color: Colors.grey),
                ),
                const SizedBox(height: 20),
                Text(
                  'Visitor Information',
                  style: AppTextStyles.sectionHeader(context),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _visitorNameController,
                  decoration: const InputDecoration(
                    labelText: 'Visitor Name *',
                    hintText: 'Enter visitor name',
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'Visitor name is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneNoController,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number *',
                    hintText: '10-digit mobile number',
                  ),
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty) {
                      return 'Mobile number is required';
                    }
                    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(trimmed)) {
                      return 'Enter a valid 10-digit mobile number starting with 6-9';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _aadhaarNumberController,
                  keyboardType: TextInputType.number,
                  maxLength: 12,
                  enabled: !_isEditing,
                  decoration: const InputDecoration(
                    labelText: 'Aadhaar Number *',
                    hintText: '12-digit Aadhaar number',
                  ),
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty) {
                      return 'Aadhaar number is required';
                    }
                    if (trimmed.length != 12 || int.tryParse(trimmed) == null) {
                      return 'Enter a valid 12-digit Aadhaar number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email Address',
                    hintText: 'Enter email (optional)',
                  ),
                ),
                const SizedBox(height: 24),
                // Extra visitors (for first-time multi registration)
                if (_extraVisitors.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Additional Visitors',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ..._extraVisitors.asMap().entries.map(
                    (entry) {
                      final index = entry.key;
                      final visitor = entry.value;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Visitor ${index + 2}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close),
                                    onPressed: () {
                                      setState(() {
                                        _extraVisitors.removeAt(index);
                                      });
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                initialValue: visitor['visitor_name'],
                                decoration: const InputDecoration(
                                  labelText: 'Visitor Name *',
                                  hintText: 'Enter visitor name',
                                ),
                                onChanged: (value) =>
                                    visitor['visitor_name'] = value,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                initialValue: visitor['phone_no'],
                                keyboardType: TextInputType.phone,
                                maxLength: 10,
                                decoration: const InputDecoration(
                                  labelText: 'Mobile Number *',
                                  hintText: '10-digit mobile number',
                                ),
                                onChanged: (value) =>
                                    visitor['phone_no'] = value,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                initialValue: visitor['aadhaar_number'],
                                keyboardType: TextInputType.number,
                                maxLength: 12,
                                decoration: const InputDecoration(
                                  labelText: 'Aadhaar Number *',
                                  hintText: '12-digit Aadhaar number',
                                ),
                                onChanged: (value) =>
                                    visitor['aadhaar_number'] = value,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                initialValue: visitor['email'],
                                keyboardType: TextInputType.emailAddress,
                                decoration: const InputDecoration(
                                  labelText: 'Email Address (optional)',
                                ),
                                onChanged: (value) =>
                                    visitor['email'] = value,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                if (!_isEditing)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _extraVisitors.add({
                            'visitor_name': '',
                            'phone_no': '',
                            'aadhaar_number': '',
                            'email': '',
                          });
                        });
                      },
                      icon: const Icon(Icons.group_add),
                      label: const Text('Add another visitor'),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  'Visit Information',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _purposeController,
                  decoration: const InputDecoration(
                    labelText: 'Purpose of Visit *',
                    hintText: 'e.g., Meeting, Delivery, etc.',
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'Purpose of visit is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _startDateController,
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'Visit Start Date *',
                          suffixIcon: Icon(Icons.calendar_month),
                        ),
                        validator: (value) {
                          if ((value ?? '').isEmpty) {
                            return 'Select visit start date';
                          }
                          return null;
                        },
                        onTap: () => _pickDate(
                          controller: _startDateController,
                          onSelected: (date) => _setStartDateFromPicker(date),
                          initialDate: _startDate,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _entryTimeController,
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'Entry Time *',
                          suffixIcon: Icon(Icons.access_time),
                        ),
                        validator: (value) {
                          if ((value ?? '').isEmpty) {
                            return 'Select entry time';
                          }
                          return null;
                        },
                        onTap: () => _pickTime(
                          controller: _entryTimeController,
                          onSelected: (time) {
                            setState(() {
                              _entryTime = time;
                              if (_startDate != null) {
                                _startDate = _applyTimeToDate(_startDate!, time);
                                _startDateController.text = _visitorDateFormat.format(_startDate!);
                              }
                            });
                          },
                          initialTime: _entryTime ?? const TimeOfDay(hour: 9, minute: 0),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _expiryDateController,
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'Visit End Date *',
                          suffixIcon: Icon(Icons.calendar_month),
                        ),
                        validator: (value) {
                          if ((value ?? '').isEmpty) {
                            return 'Select visit end date';
                          }
                          if (_startDate != null &&
                              _expiryDate != null &&
                              !_expiryDate!.isAfter(_startDate!)) {
                            return 'End date must be after start date';
                          }
                          return null;
                        },
                        onTap: () => _pickDate(
                          controller: _expiryDateController,
                          onSelected: (date) => _setEndDateFromPicker(date),
                          initialDate: _expiryDate ?? _startDate,
                          firstDate: _startDate,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _exitTimeController,
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'Exit Time *',
                          suffixIcon: Icon(Icons.access_time),
                        ),
                        validator: (value) {
                          if ((value ?? '').isEmpty) {
                            return 'Select exit time';
                          }
                          return null;
                        },
                        onTap: () => _pickTime(
                          controller: _exitTimeController,
                          onSelected: (time) {
                            setState(() {
                              _exitTime = time;
                              if (_expiryDate != null) {
                                _expiryDate = _applyTimeToDate(_expiryDate!, time);
                                _expiryDateController.text = _visitorDateFormat.format(_expiryDate!);
                              }
                            });
                          },
                          initialTime: _exitTime ?? const TimeOfDay(hour: 17, minute: 0),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _hostEmployeeController,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Host Employee *',
                    hintText: 'Logged-in employee',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Host employee is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _isSubmitting ? null : _submit,
                    icon: _isSubmitting
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Icon(_isEditing ? Icons.save : Icons.check),
                    label: Text(_isSubmitting ? 'Submitting...' : (_isEditing ? 'Update Visitor' : 'Register Visitor')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _InfoRow({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text('$label: ', style: AppTextStyles.label(context)),
          Expanded(
            child: Text(
              value,
              style: AppTextStyles.value(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: AppTextStyles.label(context),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTextStyles.value(context),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDate(dynamic value) {
  if (value == null) return '—';
  if (value is DateTime) {
    return _visitorDateFormat.format(value);
  }
  try {
    final parsed = DateTime.parse(value.toString());
    return _visitorDateFormat.format(parsed);
  } catch (_) {
    return value.toString();
  }
}

String _formatAadhaar(dynamic aadhaar) {
  if (aadhaar == null) return 'N/A';
  final str = aadhaar.toString();
  if (str.length >= 12) {
    return '${str.substring(0, 4)}-${str.substring(4, 8)}-${str.substring(8, 12)}';
  }
  return str;
}

Color _statusColor(String status) {
  final normalized = status.toLowerCase();
  if (normalized.contains('approve')) {
    return Colors.green.withOpacity(0.2);
  }
  if (normalized.contains('reject') || normalized.contains('inactive')) {
    return Colors.red.withOpacity(0.2);
  }
  if (normalized.contains('await') || normalized.contains('pending')) {
    return Colors.orange.withOpacity(0.2);
  }
  return Colors.blueGrey.withOpacity(0.2);
}

class _DocumentSection extends StatelessWidget {
  final String title;
  final String? imageUrl;

  const _DocumentSection({
    required this.title,
    this.imageUrl,
  });

  String _buildImageUrl(String? url) {
    if (url == null || url.isEmpty) return '';
    
    // If URL already starts with http, return as is
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    
    // Otherwise, prepend base URL
    final baseUrl = ApiConfig.currentBaseUrl;
    if (url.startsWith('/')) {
      return '$baseUrl$url';
    }
    return '$baseUrl/$url';
  }

  @override
  Widget build(BuildContext context) {
    final finalUrl = _buildImageUrl(imageUrl);
    
    if (finalUrl.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                finalUrl,
                width: double.infinity,
                height: 200,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    width: double.infinity,
                    height: 200,
                    color: Colors.grey[200],
                    child: Center(
                      child: CircularProgressIndicator(
                        value: loadingProgress.expectedTotalBytes != null
                            ? loadingProgress.cumulativeBytesLoaded /
                                loadingProgress.expectedTotalBytes!
                            : null,
                      ),
                    ),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    width: double.infinity,
                    height: 200,
                    color: Colors.grey[200],
                    child: const Center(
                      child: Icon(Icons.error_outline, size: 48, color: Colors.grey),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemsSection extends StatelessWidget {
  final List<dynamic> items;

  const _ItemsSection({required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Items/Appliances',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            ...items.asMap().entries.map((entry) {
              final item = entry.value;
              final index = entry.key;
              final name = item is Map ? (item['name'] ?? item['appliance_name'] ?? '') : item.toString();
              final serialNo = item is Map ? (item['serial_no'] ?? item['sr_no'] ?? '') : '';
              
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${index + 1}. ',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Name: $name',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          if (serialNo.isNotEmpty)
                            Text(
                              'Serial No: $serialNo',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Colors.grey[600],
                                  ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
