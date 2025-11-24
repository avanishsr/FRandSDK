import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import 'home_tab.dart';
import '../services/visitor_service.dart';
import '../services/employee_service.dart';

final DateFormat _visitorDateFormat = DateFormat('dd MMM yyyy');
final DateFormat _visitorDateTimeFormat = DateFormat('dd MMM yyyy HH:mm');

enum VisitorDateFilter { today, upcoming, past, all }

class VisitorsTab extends StatefulWidget {
  const VisitorsTab({super.key});

  @override
  State<VisitorsTab> createState() => _VisitorsTabState();
}

class _VisitorsTabState extends State<VisitorsTab> {
  final VisitorService _visitorService = VisitorService();
  final EmployeeService _employeeService = EmployeeService();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _visitors = [];
  List<Map<String, dynamic>> _employees = [];
  bool _isLoading = true;
  bool _isDeleting = false;
  String? _errorMessage;
  String _searchQuery = '';
  String? _statusFilter;
  VisitorDateFilter _dateFilter = VisitorDateFilter.all;

  @override
  void initState() {
    super.initState();
    _loadVisitors();
    _loadEmployees();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
      final visitors = await _visitorService.getVisitors();
      if (!mounted) return;
      setState(() {
        _visitors = visitors;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error loading visitors: ${e.toString()}';
      });
    }
  }

  List<Map<String, dynamic>> get _filteredVisitors {
    final query = _searchQuery.toLowerCase();
    final statusTarget = _statusFilter;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = todayStart.add(const Duration(days: 1));

    return _visitors.where((visitor) {
      // Search filter
      if (query.isNotEmpty) {
        final visitorName = (visitor['visitor_name'] ?? '').toString().toLowerCase();
        final phoneNo = (visitor['phone_no'] ?? '').toString().toLowerCase();
        final purpose = (visitor['latestAppointment']?['purpose_of_visit'] ?? 
                        visitor['purpose_of_visit'] ?? '').toString().toLowerCase();
        final visitorId = (visitor['visitor_id'] ?? '').toString().toLowerCase();
        
        if (!visitorName.contains(query) && 
            !phoneNo.contains(query) && 
            !purpose.contains(query) &&
            !visitorId.contains(query)) {
          return false;
        }
      }

      // Status filter
      if (statusTarget != null && statusTarget.isNotEmpty) {
        final appointmentStatus = (visitor['latestAppointment']?['appointment_status'] ?? 
                                   visitor['appointment_status'] ?? '').toString().toLowerCase();
        final visitorStatus = (visitor['visitor_status'] ?? '').toString().toLowerCase();
        
        if (appointmentStatus != statusTarget.toLowerCase() && 
            visitorStatus != statusTarget.toLowerCase()) {
          return false;
        }
      }

      // Date filter
      if (_dateFilter != VisitorDateFilter.all) {
        final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
        final startDateStr = appointment['start_date'] ?? visitor['start_date'];
        
        if (startDateStr == null) {
          // If no date, exclude from today/upcoming, include in past/all
          if (_dateFilter == VisitorDateFilter.today || _dateFilter == VisitorDateFilter.upcoming) {
            return false;
          }
          return true;
        }

        try {
          final startDate = DateTime.parse(startDateStr.toString());
          final startDateOnly = DateTime(startDate.year, startDate.month, startDate.day);

          switch (_dateFilter) {
            case VisitorDateFilter.today:
              return startDateOnly.isAtSameMomentAs(todayStart) || 
                     (startDateOnly.isBefore(todayEnd) && startDateOnly.isAfter(todayStart.subtract(const Duration(days: 1))));
            case VisitorDateFilter.upcoming:
              return startDateOnly.isAfter(todayStart);
            case VisitorDateFilter.past:
              return startDateOnly.isBefore(todayStart);
            case VisitorDateFilter.all:
              return true;
          }
        } catch (e) {
          // If date parsing fails, include it (better to show than hide)
          return true;
        }
      }

      return true;
    }).toList();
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
              // Date Filter Tabs
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _DateFilterChip(
                        label: 'All',
                        isSelected: _dateFilter == VisitorDateFilter.all,
                        onTap: () => setState(() => _dateFilter = VisitorDateFilter.all),
                      ),
                      const SizedBox(width: 8),
                      _DateFilterChip(
                        label: 'Today',
                        isSelected: _dateFilter == VisitorDateFilter.today,
                        onTap: () => setState(() => _dateFilter = VisitorDateFilter.today),
                      ),
                      const SizedBox(width: 8),
                      _DateFilterChip(
                        label: 'Upcoming',
                        isSelected: _dateFilter == VisitorDateFilter.upcoming,
                        onTap: () => setState(() => _dateFilter = VisitorDateFilter.upcoming),
                      ),
                      const SizedBox(width: 8),
                      _DateFilterChip(
                        label: 'Past',
                        isSelected: _dateFilter == VisitorDateFilter.past,
                        onTap: () => setState(() => _dateFilter = VisitorDateFilter.past),
                      ),
                    ],
                  ),
                ),
              ),
              if (_visitors.isEmpty)
                _buildEmptyState(context)
              else if (filteredVisitors.isEmpty)
                _buildEmptyState(context, showNoMatch: true)
              else
                ...filteredVisitors.map(
                  (visitor) => _VisitorCard(
                    visitor: visitor,
                    onView: () => _showVisitorDetails(visitor),
                    onEdit: () => _openEditVisitorSheet(visitor),
                    onDelete: visitor['_id'] != null
                        ? () => _confirmDelete(visitor['_id'].toString(), 
                            visitor['visitor_name']?.toString() ?? '')
                        : null,
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          bottom: 24,
          right: 16,
          child: FloatingActionButton.extended(
            onPressed: _openAddVisitorSheet,
            icon: const Icon(Icons.add),
            label: const Text('Add Visitor'),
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

  Widget _buildEmptyState(BuildContext context, {bool showNoMatch = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        child: Column(
          children: [
          Icon(
            showNoMatch ? Icons.search_off : Icons.person_outline,
            size: 64,
            color: Colors.grey,
          ),
            const SizedBox(height: 16),
            Text(
            showNoMatch ? 'No visitors match your filters' : 'No visitors registered yet',
              style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
            showNoMatch
                ? 'Try adjusting your search keywords or filters.'
                : 'Add your first visitor to get started.',
            textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey),
            ),
            const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _openAddVisitorSheet,
            icon: const Icon(Icons.add),
            label: const Text('Add Visitor'),
            ),
          ],
        ),
      );
    }

  Future<void> _openAddVisitorSheet() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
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

  Future<void> _confirmDelete(String id, String visitorName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Visitor'),
        content: Text('Are you sure you want to delete $visitorName? This action cannot be undone.'),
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
      await _visitorService.deleteVisitor(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Visitor $visitorName deleted')),
      );
      await _loadVisitors();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to delete visitor: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isDeleting = false);
      }
    }
  }

  void _showVisitorDetails(Map<String, dynamic> visitor) {
    final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.8,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, controller) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: ListView(
            controller: controller,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Visitor Details',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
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
                    label: Text((appointment['appointment_status'] ?? 
                                visitor['visitor_status'] ?? 'Pending').toString()),
                    backgroundColor: _statusColor(
                      (appointment['appointment_status'] ?? visitor['visitor_status'] ?? '').toString()
                    ),
                  ),
                ],
              ),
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openEditVisitorSheet(visitor);
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                    ),
                  ),
                  const SizedBox(width: 12),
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
}

class _VisitorCard extends StatelessWidget {
  final Map<String, dynamic> visitor;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  const _VisitorCard({
    required this.visitor,
    required this.onView,
    required this.onEdit,
    this.onDelete,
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
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text(
                      'Edit',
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
  final TextEditingController _hostEmployeeController = TextEditingController();

  DateTime? _startDate;
  DateTime? _expiryDate;
  File? _aadhaarPhoto;
  File? _selfiePhoto;
  String? _selectedEmployeeId;
  bool _isSubmitting = false;

  bool get _isEditing => widget.visitor != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing && widget.visitor != null) {
      _loadVisitorData(widget.visitor!);
    }
  }

  void _loadVisitorData(Map<String, dynamic> visitor) {
    final appointment = visitor['latestAppointment'] ?? visitor['appointment'] ?? {};
    
    _visitorNameController.text = visitor['visitor_name'] ?? '';
    _phoneNoController.text = visitor['phone_no'] ?? '';
    _aadhaarNumberController.text = visitor['aadhaar_number'] ?? '';
    _emailController.text = visitor['email'] ?? '';
    _purposeController.text = appointment['purpose_of_visit'] ?? visitor['purpose_of_visit'] ?? '';
    _hostEmployeeController.text = appointment['temp_emp_name'] ?? visitor['employee_name'] ?? '';
    _selectedEmployeeId = appointment['temp_emp_id'] ?? visitor['host_Emp_id'] ?? '';
    
    if (appointment['start_date'] != null) {
      try {
        _startDate = DateTime.parse(appointment['start_date'].toString());
        _startDateController.text = _visitorDateFormat.format(_startDate!);
      } catch (e) {
        // Ignore parse errors
      }
    }
    
    if (appointment['expiry_date'] != null) {
      try {
        _expiryDate = DateTime.parse(appointment['expiry_date'].toString());
        _expiryDateController.text = _visitorDateFormat.format(_expiryDate!);
      } catch (e) {
        // Ignore parse errors
      }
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    // Build visitor object - only include email if not empty
    final visitorObj = <String, dynamic>{
      'visitor_name': _visitorNameController.text.trim(),
      'phone_no': _phoneNoController.text.trim(),
      'aadhaar_number': _aadhaarNumberController.text.trim(),
    };
    
    // Add email only if provided
    final email = _emailController.text.trim();
    if (email.isNotEmpty) {
      visitorObj['email'] = email;
    }

    final payload = <String, dynamic>{
      'visitors': [visitorObj],
      'purpose_of_visit': _purposeController.text.trim(),
      'start_date': _startDate?.toIso8601String(),
      'expiry_date': _expiryDate?.toIso8601String(),
    };
    
    // Add host_Emp_id only if selected
    if (_selectedEmployeeId != null && _selectedEmployeeId!.isNotEmpty) {
      payload['host_Emp_id'] = _selectedEmployeeId;
    }

    // Remove null/empty values only from top-level (not from visitor object)
    payload.removeWhere((key, value) => value == null || (value is String && value.isEmpty));

    try {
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
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed to ${_isEditing ? 'update' : 'create'} visitor: $e');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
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
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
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
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey),
                ),
                const SizedBox(height: 24),
                Text(
                  'Visitor Information',
                  style: Theme.of(context).textTheme.titleMedium,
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
                TextFormField(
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
                    onSelected: (date) => _startDate = date,
                    initialDate: _startDate,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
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
                    if (_startDate != null && _expiryDate != null && _expiryDate!.isBefore(_startDate!)) {
                      return 'End date cannot be before start date';
                    }
                    return null;
                  },
                  onTap: () => _pickDate(
                    controller: _expiryDateController,
                    onSelected: (date) => _expiryDate = date,
                    initialDate: _expiryDate ?? _startDate,
                    firstDate: _startDate,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedEmployeeId,
                  decoration: const InputDecoration(
                    labelText: 'Host Employee',
                    hintText: 'Select host employee (optional)',
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('None')),
                    ...widget.employees.map((emp) => DropdownMenuItem(
                      value: emp['_id']?.toString() ?? emp['employee_id']?.toString(),
                      child: Text('${emp['employee_name'] ?? emp['employee_id'] ?? 'N/A'}'),
                    )),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedEmployeeId = value;
                      if (value != null) {
                        final emp = widget.employees.firstWhere(
                          (e) => (e['_id']?.toString() ?? e['employee_id']?.toString()) == value,
                          orElse: () => {},
                        );
                        _hostEmployeeController.text = emp['employee_name'] ?? '';
                      } else {
                        _hostEmployeeController.clear();
                      }
                    });
                  },
                ),
                const SizedBox(height: 24),
                Text(
                  'Documents (Optional)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aadhaar Photo'),
                  subtitle: Text(_fileLabel(_aadhaarPhoto)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _pickImage(ImageSource.camera, onPicked: (f) => _aadhaarPhoto = f),
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('Camera'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _pickFile(onPicked: (f) => _aadhaarPhoto = f),
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Upload'),
                      ),
                    ],
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Selfie Photo'),
                  subtitle: Text(_fileLabel(_selfiePhoto)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _pickImage(ImageSource.camera, onPicked: (f) => _selfiePhoto = f),
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('Camera'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _pickImage(ImageSource.gallery, onPicked: (f) => _selfiePhoto = f),
                        icon: const Icon(Icons.photo_library),
                        label: const Text('Gallery'),
                      ),
                    ],
                  ),
                ),
                Text(
                  'Accepted formats: PDF, JPG, PNG. Max size 5 MB per file.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey),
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
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Text('$label: ', style: Theme.of(context).textTheme.bodySmall),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium,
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
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium,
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

class _DateFilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _DateFilterChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onTap(),
      selectedColor: Theme.of(context).colorScheme.primaryContainer,
      checkmarkColor: Theme.of(context).colorScheme.onPrimaryContainer,
      labelStyle: TextStyle(
        color: isSelected
            ? Theme.of(context).colorScheme.onPrimaryContainer
            : Theme.of(context).colorScheme.onSurface,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }
}
