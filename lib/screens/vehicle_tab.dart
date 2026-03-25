import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';

import 'home_tab.dart';
import '../services/vehicle_service.dart';
import '../services/auth_service.dart';
import '../services/employee_service.dart';
import '../utils/app_text_styles.dart';

final DateFormat _vehicleDateFormat = DateFormat('dd MMM yyyy');

class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return TextEditingValue(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
    );
  }
}

class VehicleTab extends StatefulWidget {
  const VehicleTab({super.key});

  @override
  State<VehicleTab> createState() => _VehicleTabState();
}

class _VehicleTabState extends State<VehicleTab> {
  final VehicleService _vehicleService = VehicleService();
  final TextEditingController _searchController = TextEditingController();
  final Map<String, String> _statusOptions = const {
    'pending': 'Awaiting Approval',
    'approved': 'Approved',
    'rejected': 'Reject',
  };

  List<Map<String, dynamic>> _vehicles = [];
  bool _isLoading = true;
  bool _isDeleting = false;
  String? _errorMessage;
  String _searchQuery = '';
  String? _statusFilter;
  String? _typeFilter;

  @override
  void initState() {
    super.initState();
    _loadVehicles();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadVehicles() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final vehicles = await _vehicleService.getVehicles();
      if (!mounted) return;
      setState(() {
        _vehicles = vehicles;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error loading vehicles: ${e.toString()}';
      });
    }
  }

  List<Map<String, dynamic>> get _filteredVehicles {
    final query = _searchQuery.toLowerCase();
    final statusTarget = _statusFilter != null ? _statusOptions[_statusFilter!] : null;

    return _vehicles.where((vehicle) {
      if (query.isNotEmpty) {
        final searchable = '${vehicle['vehicle_number'] ?? ''} ${vehicle['vehicle_registered_on_owner_name'] ?? ''}'.toLowerCase();
        if (!searchable.contains(query)) {
          return false;
        }
      }

      if (statusTarget != null && statusTarget.isNotEmpty) {
        final currentStatus = (vehicle['vehicle_notification_status'] ?? '').toString();
        if (currentStatus.isEmpty || currentStatus.toLowerCase() != statusTarget.toLowerCase()) {
          return false;
        }
      }

      if (_typeFilter != null && _typeFilter!.isNotEmpty) {
        final category = (vehicle['vehicle_category'] ?? vehicle['vehicle_type'] ?? '').toString();
        if (category.isEmpty || category.toLowerCase() != _typeFilter!.toLowerCase()) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  List<String> get _typeOptions {
    final set = <String>{};
    for (final vehicle in _vehicles) {
      final value = (vehicle['vehicle_category'] ?? vehicle['vehicle_type'])?.toString().trim();
      if (value != null && value.isNotEmpty) {
        set.add(value);
      }
    }

    if (set.isEmpty) {
      return const ['Car', 'Bike', 'Truck', 'Bus'];
    }

    final list = set.toList()..sort();
    return list;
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
              onPressed: _loadVehicles,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final filteredVehicles = _filteredVehicles;

    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _loadVehicles,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 140),
            children: [
              // Blue header for visual consistency with other tabs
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
                                Icons.directions_car_filled_outlined,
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
                                    'My Vehicles',
                                    style: AppTextStyles.screenTitle(context).copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Register and manage your personal vehicles.',
                                    style: AppTextStyles.subtitle(context).copyWith(
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_vehicles.isEmpty)
                _buildEmptyState(context)
              else if (filteredVehicles.isEmpty)
                _buildEmptyState(context, showNoMatch: true)
              else
                ...filteredVehicles.map(
                  (vehicle) {
                    final status = (vehicle['vehicle_notification_status'] ??
                            'Awaiting Approval')
                        .toString();
                    final isApproved = status == 'Approved';
                    final canShowQr = isApproved; // Only check approval status
                    final vehicleNumber =
                        vehicle['vehicle_number']?.toString() ??
                            vehicle['vehicle_registration_number']?.toString() ??
                            'Vehicle';
                    final qrData = vehicle['vehicle_qr_code']?.toString();
                    final vehicleId = vehicle['_id']?.toString();

                    return _VehicleCard(
                      vehicle: vehicle,
                      canShowQr: canShowQr,
                      isApproved: isApproved,
                      onView: () => _showVehicleDetails(vehicle),
                      onQr: canShowQr
                          ? () => _showQrCode(qrData, vehicleNumber)
                          : null,
                      onDownload: canShowQr
                          ? () => _downloadQrCode(qrData, vehicleNumber)
                          : null,
                      onDownloadPass: isApproved && vehicleId != null
                          ? () => _downloadVehiclePass(vehicleId, vehicleNumber, vehicle)
                          : null,
                      onDelete: vehicle['_id'] != null
                          ? () => _confirmDelete(
                                vehicle['_id'].toString(),
                                vehicle['vehicle_number']?.toString() ?? '',
                              )
                          : null,
                    );
                  },
                ),
            ],
          ),
        ),
        // Only show FAB when there are vehicles
        if (_vehicles.isNotEmpty)
          Positioned(
            bottom: 24,
            right: 16,
            child: FloatingActionButton.extended(
              heroTag: "vehicle_fab",
              onPressed: () {
                // Frontend guard: max 2 vehicles per employee
                if (_vehicles.length >= 2) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content:
                          Text('You can register a maximum of 2 vehicles.'),
                    ),
                  );
                  return;
                }
                _openAddVehicleSheet();
              },
              icon: const Icon(Icons.add),
              label: const Text('Add Vehicle'),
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

  Widget _buildSummary(BuildContext context) {
    final total = _vehicles.length;
    final pending = _vehicles.where((v) => (v['vehicle_notification_status'] ?? '').toString().toLowerCase() == 'awaiting approval').length;
    final approved = _vehicles.where((v) => (v['vehicle_notification_status'] ?? '').toString().toLowerCase() == 'approved').length;

    return HomeCard(
      title: 'Vehicle Summary',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _StatItem(
            label: 'Total',
            value: '$total',
            icon: Icons.directions_car,
            color: Theme.of(context).colorScheme.primary,
          ),
          _StatItem(
            label: 'Pending',
            value: '$pending',
            icon: Icons.hourglass_top,
            color: Colors.orange,
          ),
          _StatItem(
            label: 'Approved',
            value: '$approved',
            icon: Icons.verified,
            color: Colors.green,
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: 'Search by number or owner',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
          ),
          onChanged: (value) => setState(() => _searchQuery = value.trim()),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _statusFilter ?? '',
                decoration: const InputDecoration(
                  labelText: 'Approval Status',
                  prefixIcon: Icon(Icons.verified_user_outlined),
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('All Statuses')),
                  ..._statusOptions.entries.map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                  ),
                ],
                onChanged: (value) {
                  setState(() => _statusFilter = value == null || value.isEmpty ? null : value);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _typeFilter ?? '',
                decoration: const InputDecoration(
                  labelText: 'Vehicle Type',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('All Types')),
                  ..._typeOptions.map(
                    (type) => DropdownMenuItem(
                      value: type,
                      child: Text(type),
                    ),
                  ),
                ],
                onChanged: (value) {
                  setState(() => _typeFilter = value == null || value.isEmpty ? null : value);
                },
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () {
              _searchController.clear();
              setState(() {
                _searchQuery = '';
                _statusFilter = null;
                _typeFilter = null;
              });
            },
            icon: const Icon(Icons.filter_alt_off),
            label: const Text('Reset filters'),
          ),
        )
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context, {bool showNoMatch = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Column(
        children: [
          Icon(
            showNoMatch ? Icons.search_off : Icons.directions_car_outlined,
            size: 64,
            color: Colors.grey,
          ),
          const SizedBox(height: 16),
          Text(
            showNoMatch ? 'No vehicles match your filters' : 'No vehicles registered yet',
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            showNoMatch
                ? 'Try adjusting your search keywords or filters.'
                : 'Add your first vehicle to get started.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _openAddVehicleSheet,
            icon: const Icon(Icons.add),
            label: const Text('Add Vehicle'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddVehicleSheet() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddVehicleSheet(vehicleService: _vehicleService),
    );

    if (added == true) {
      await _loadVehicles();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vehicle submitted for approval')),
      );
    }
  }

  Future<void> _confirmDelete(String id, String vehicleNumber) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove vehicle'),
        content: Text('Remove $vehicleNumber from your list? You can always register it again later.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      setState(() => _isDeleting = true);
      await _vehicleService.deleteVehicle(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Vehicle $vehicleNumber removed')),
      );
      await _loadVehicles();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to remove vehicle: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isDeleting = false);
      }
    }
  }

  void _showVehicleDetails(Map<String, dynamic> vehicle) {
    final vehicleNumber = vehicle['vehicle_number'] ?? vehicle['vehicle_registration_number'] ?? 'Vehicle';
    final status = (vehicle['vehicle_notification_status'] ?? 'Awaiting Approval').toString();
    final canShowQr = status == 'Approved';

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
                      'Vehicle Details',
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
              Chip(
                label: Text((vehicle['vehicle_notification_status'] ?? 'Awaiting Approval').toString()),
                backgroundColor: _statusColor(vehicle['vehicle_notification_status']?.toString() ?? ''),
              ),
              // Show rejection reason if vehicle is rejected
              if ((status.toLowerCase().contains('reject') || status.toLowerCase() == 'rejected') && 
                  vehicle['vehicle_rejection_reason'] != null && 
                  vehicle['vehicle_rejection_reason'].toString().trim().isNotEmpty) ...[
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
                        vehicle['vehicle_rejection_reason'].toString(),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.red.shade900,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              _DetailRow('Vehicle Number', vehicle['vehicle_number'] ?? vehicle['vehicle_registration_number'] ?? 'N/A'),
              _DetailRow('Vehicle Type', vehicle['vehicle_category'] ?? vehicle['vehicle_type'] ?? 'N/A'),
              _DetailRow('Owner Name', vehicle['vehicle_registered_on_owner_name'] ?? '—'),
              _DetailRow('Aadhaar Number', vehicle['aadhaar_number'] ?? '—'),
              _DetailRow('Driver Name', vehicle['vehicle_driver_name'] ?? '—'),
              _DetailRow('DL Number', vehicle['vehicle_driver_DL_number'] ?? '—'),
              _DetailRow('DL Valid Upto', _formatDate(vehicle['vehicle_driver_DL_valid_upto'])),
              _DetailRow('RC Number', vehicle['vehicle_rc_no'] ?? '—'),
              _DetailRow('RC Valid Upto', _formatDate(vehicle['vehicle_rc_valid_upto'])),
              _DetailRow('Insurance Company', vehicle['vehicle_insurance_company'] ?? '—'),
              _DetailRow('Insurance Policy', vehicle['vehicle_insurance_policy_no'] ?? '—'),
              _DetailRow('Insurance Valid Upto', _formatDate(vehicle['vehicle_insurance_valid_upto'])),
              _DetailRow('Created On', _formatDate(vehicle['createdAt'])),
              const SizedBox(height: 16),
              if (canShowQr) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _showQrCode(
                          vehicle['vehicle_qr_code']?.toString(),
                          vehicleNumber,
                        ),
                        icon: const Icon(Icons.qr_code_2_outlined),
                        label: const Text('View QR'),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const Text(
                  'QR code will be available after the vehicle is approved and active.',
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showQrCode(String? base64Data, String vehicleNumber) async {
    if (base64Data == null || base64Data.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('QR code not available yet')),
      );
      return;
    }

    try {
      final raw = base64Data.contains(',') ? base64Data.split(',').last : base64Data;
      final bytes = base64Decode(raw);
      if (!mounted) return;

      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('QR • $vehicleNumber'),
          content: SizedBox(
            width: 220,
            height: 220,
            child: Image.memory(bytes, fit: BoxFit.contain),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to render QR code: $e')),
      );
    }
  }

  Future<void> _downloadQrCode(String? base64Data, String vehicleNumber) async {
    if (base64Data == null || base64Data.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('QR code not available yet')),
      );
      return;
    }

    try {
      var hasAccess = await Gal.hasAccess(toAlbum: true);
      if (!hasAccess) {
        hasAccess = await Gal.requestAccess(toAlbum: true);
      }
      if (!hasAccess) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Storage permission denied')),
        );
        return;
      }

      final raw = base64Data.contains(',') ? base64Data.split(',').last : base64Data;
      final bytes = base64Decode(raw);
      final safeName = vehicleNumber.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_').replaceAll(RegExp('_+'), '_');
      final fileName = 'qr_${safeName.isEmpty ? 'vehicle' : safeName}_${DateTime.now().millisecondsSinceEpoch}';
      await Gal.putImageBytes(bytes, name: fileName, album: 'CLMS Vehicles');

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('QR saved to gallery')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to download QR: $e')),
      );
    }
  }

  Future<void> _downloadVehiclePass(String vehicleId, String vehicleNumber, Map<String, dynamic> vehicle) async {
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
                  Text('Downloading vehicle pass...'),
                ],
              ),
            ),
          ),
        ),
      );

      final userType = vehicle['user_type']?.toString() ?? 'employee';
      final referenceId = vehicle['reference_id']?.toString();

      final filePath = await _vehicleService.downloadVehiclePass(
        vehicleId,
        vehicleNumber,
        userType: userType,
        referenceId: referenceId,
      );
      
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading dialog

      final fileName = filePath.split(RegExp(r'[\\/]')).last;
      final folderPath = filePath.replaceFirst(RegExp(r'[\\/]'+RegExp.escape(fileName)+r'$'), '');

      // Show info + open the PDF so user can Save/Share from their viewer
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Vehicle pass downloaded: $fileName\nFolder: $folderPath'),
        ),
      );

      await OpenFilex.open(filePath);
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // Close loading dialog if still open
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to download vehicle pass: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

}

class _VehicleCard extends StatelessWidget {
  final Map<String, dynamic> vehicle;
  final VoidCallback onView;
  final VoidCallback? onQr;
  final VoidCallback? onDownload;
  final VoidCallback? onDownloadPass;
  final VoidCallback? onDelete;
  final bool canShowQr;
  final bool isApproved;

  const _VehicleCard({
    required this.vehicle,
    required this.onView,
    required this.canShowQr,
    required this.isApproved,
    this.onQr,
    this.onDownload,
    this.onDownloadPass,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final vehicleNumber = vehicle['vehicle_number'] ?? vehicle['vehicle_registration_number'] ?? 'N/A';
    final owner = vehicle['vehicle_registered_on_owner_name'] ?? '—';
    final driver = vehicle['vehicle_driver_name'] ?? '—';
    final status = (vehicle['vehicle_notification_status'] ?? 'Awaiting Approval').toString();
    final vehicleType = vehicle['vehicle_category'] ?? vehicle['vehicle_type'] ?? 'N/A';
    final aadhaar = vehicle['aadhaar_number'] ?? '—';
    final rcExpiry = _formatDate(vehicle['vehicle_rc_valid_upto']);

    return HomeCard(
      title: vehicleNumber,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            vehicleType,
            style: AppTextStyles.bodyMedium(context),
          ),
          const SizedBox(height: 10),
          Chip(
            label: Text(status, style: AppTextStyles.bodySmall(context)),
            backgroundColor: _statusColor(status),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          const SizedBox(height: 12),
          _InfoRow(
            label: 'Owner',
            value: owner,
            icon: Icons.person_outline,
          ),
          _InfoRow(
            label: 'Driver',
            value: driver,
            icon: Icons.badge_outlined,
          ),
          _InfoRow(
            label: 'Aadhaar',
            value: aadhaar,
            icon: Icons.credit_card,
          ),
          _InfoRow(
            label: 'RC Valid Upto',
            value: rcExpiry,
            icon: Icons.calendar_month,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: onView,
                    icon: const Icon(Icons.info_outline, size: 18),
                    label: Text(
                      'Details',
                      style: AppTextStyles.buttonText(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: canShowQr ? onQr : null,
                    icon: const Icon(Icons.qr_code, size: 18),
                    label: Text(
                      canShowQr ? 'View QR' : 'QR after approval',
                      style: AppTextStyles.buttonText(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: canShowQr ? onDownload : null,
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: Text(
                      'Download QR',
                      style: AppTextStyles.buttonText(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              if (onDelete != null) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Remove',
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_forever, color: Colors.red, size: 22),
                  padding: const EdgeInsets.all(8),
                  constraints: const BoxConstraints(),
                ),
              ],
            ],
          ),
          if (isApproved && onDownloadPass != null) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: FilledButton.icon(
                onPressed: onDownloadPass,
                icon: const Icon(Icons.description, size: 18),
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

class AddVehicleSheet extends StatefulWidget {
  final VehicleService vehicleService;
  const AddVehicleSheet({super.key, required this.vehicleService});

  @override
  State<AddVehicleSheet> createState() => _AddVehicleSheetState();
}

class _AddVehicleSheetState extends State<AddVehicleSheet> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _vehicleNumberController = TextEditingController();
  final TextEditingController _vehicleCategoryController = TextEditingController();
  final TextEditingController _rcNumberController = TextEditingController();
  final TextEditingController _rcExpiryController = TextEditingController();
  final TextEditingController _insuranceCompanyController = TextEditingController();
  final TextEditingController _insurancePolicyController = TextEditingController();
  final TextEditingController _insuranceValidController = TextEditingController();
  final TextEditingController _ownerNameController = TextEditingController();
  final TextEditingController _driverNameController = TextEditingController();
  final TextEditingController _driverDlController = TextEditingController();
  final TextEditingController _driverDobController = TextEditingController();
  final TextEditingController _dlExpiryController = TextEditingController();

  DateTime? _rcExpiryDate;
  DateTime? _insuranceExpiryDate;
  DateTime? _dlExpiryDate;
  DateTime? _driverDobDate;
  File? _rcFile;
  File? _dlFile;
  File? _additionalFile;
  bool _isSubmitting = false;
  bool _isFetchingRc = false;
  bool _isFetchingDl = false;
  bool _rcManualEntry = false;
  bool _dlManualEntry = false;

  @override
  void dispose() {
    _vehicleNumberController.dispose();
    _vehicleCategoryController.dispose();
    _rcNumberController.dispose();
    _rcExpiryController.dispose();
    _insuranceCompanyController.dispose();
    _insurancePolicyController.dispose();
    _insuranceValidController.dispose();
    _ownerNameController.dispose();
    _driverNameController.dispose();
    _driverDlController.dispose();
    _driverDobController.dispose();
    _dlExpiryController.dispose();
    super.dispose();
  }

  Future<void> _fetchRcDetails() async {
    final vehicleNumber = _vehicleNumberController.text.trim().toUpperCase();
    if (vehicleNumber.isEmpty) {
      _showSnack('Enter vehicle number before fetching RC details');
      return;
    }

    setState(() => _isFetchingRc = true);
    try {
      final data = await widget.vehicleService.fetchRcDetails({'vehicleNumber': vehicleNumber});
      if (!mounted) return;
      if (data['success'] == true) {
        setState(() {
          _vehicleNumberController.text = vehicleNumber;
          _vehicleCategoryController.text = (data['vehicleType'] ?? '').toString();
          _rcNumberController.text = (data['rcNumber'] ?? '').toString();
          final rcExpiryRaw = data['rcExpiryDate']?.toString();
          final insuranceUptoRaw = data['insuranceUpto']?.toString();
          final ownerName = data['ownerName']?.toString();

          if (ownerName != null && ownerName.isNotEmpty) {
            _ownerNameController.text = ownerName;
          }

          if (rcExpiryRaw != null && rcExpiryRaw.isNotEmpty) {
            final parsed = DateTime.tryParse(rcExpiryRaw);
            if (parsed != null) {
              _rcExpiryDate = parsed;
              _rcExpiryController.text = _vehicleDateFormat.format(parsed);
            }
          }

          if (insuranceUptoRaw != null && insuranceUptoRaw.isNotEmpty) {
            final parsed = DateTime.tryParse(insuranceUptoRaw);
            if (parsed != null) {
              _insuranceExpiryDate = parsed;
              _insuranceValidController.text = _vehicleDateFormat.format(parsed);
            }
          }

          _insuranceCompanyController.text = (data['insuranceCompany'] ?? '').toString();
          _insurancePolicyController.text = (data['insurancePolicyNumber'] ?? '').toString();
        });
      } else {
        _showSnack(data['message']?.toString() ?? 'Vehicle details not found. Please verify the number.');
      }
    } catch (e) {
      _showSnack('Failed to fetch RC details: $e');
    } finally {
      if (mounted) {
        setState(() => _isFetchingRc = false);
      }
    }
  }

  Future<void> _fetchDlDetails() async {
    final dlNumber = _driverDlController.text.trim().toUpperCase();
    final dobText = _driverDobController.text.trim();
    
    if (dlNumber.isEmpty) {
      _showSnack('Enter driver license number before fetching DL details');
      return;
    }
    
    if (dobText.isEmpty || _driverDobDate == null) {
      _showSnack('Select date of birth before fetching DL details');
      return;
    }

    // Format DOB as YYYY-MM-DD to match web payload
    final dobIso = _driverDobDate!.toIso8601String().split('T').first;

    setState(() => _isFetchingDl = true);
    try {
      // Get current role
      final authService = AuthService();
      final userData = await authService.getUserData();
      final roles = userData?['roles'];
      String role = 'Employee';
      if (roles is List && roles.isNotEmpty) {
        role = roles.first.toString();
      }
      
      final data = await widget.vehicleService.fetchDlDetails(role, {
        'vehicleDriverDLNumber': dlNumber,
        'aadhaarNumber': '',
        'dateOfBirth': dobIso,
      });
      
      if (!mounted) return;
      if (data['success'] == true) {
        setState(() {
          _driverNameController.text = (data['vehicleDriverName'] ?? '').toString();
          
          final dlExpiryRaw = data['vehicleDriverDlExpiryDate']?.toString();
          if (dlExpiryRaw != null && dlExpiryRaw.isNotEmpty) {
            final parsed = DateTime.tryParse(dlExpiryRaw);
            if (parsed != null) {
              _dlExpiryDate = parsed;
              _dlExpiryController.text = _vehicleDateFormat.format(parsed);
            }
          }
        });
      } else {
        _showSnack(data['message']?.toString() ?? 'DL details not found. Please verify the DL number.');
      }
    } catch (e) {
      _showSnack('Failed to fetch DL details: $e');
    } finally {
      if (mounted) {
        setState(() => _isFetchingDl = false);
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_dlExpiryDate != null && _dlExpiryDate!.isBefore(DateTime.now())) {
      _showSnack('Driver license has expired.');
      return;
    }

    setState(() => _isSubmitting = true);

    // Get employee ID from logged-in user
    final authService = AuthService();
    final userData = await authService.getUserData();
    final employeeMongoId = userData?['user_reference_id']?.toString() ??
        userData?['userReferenceId']?.toString() ??
        userData?['userEmpId']?.toString();

    // Get formatted employee_id (like EMP-016) for host_Emp_id
    String? formattedEmployeeId;
    String? employeeIdForReference;
    
    if (employeeMongoId != null && employeeMongoId.isNotEmpty) {
      try {
        final employeeService = EmployeeService();
        final employeeDetails = await employeeService.getEmployeeDetails(employeeMongoId);
        formattedEmployeeId = employeeDetails['employee_id']?.toString();
        employeeIdForReference = employeeMongoId; // Use MongoDB ID for reference_id
      } catch (e) {
        print('⚠️ Failed to fetch employee details: $e');
        // Fallback: use MongoDB ID if employee details fetch fails
        employeeIdForReference = employeeMongoId;
      }
    }

    final payload = <String, dynamic>{
      'vehicle_number': _vehicleNumberController.text.trim().toUpperCase(),
      'vehicle_category': _vehicleCategoryController.text.trim(),
      'vehicle_rc_no': _rcNumberController.text.trim(),
      'vehicle_rc_valid_upto': _rcExpiryDate?.toIso8601String(),
      'vehicle_insurance_company': _insuranceCompanyController.text.trim(),
      'vehicle_insurance_policy_no': _insurancePolicyController.text.trim(),
      'vehicle_insurance_valid_upto': _insuranceExpiryDate?.toIso8601String(),
      'vehicle_registered_on_owner_name': _ownerNameController.text.trim(),
      'vehicle_driver_name': _driverNameController.text.trim(),
      'vehicle_driver_DL_number': _driverDlController.text.trim(),
      'vehicle_driver_DL_valid_upto': _dlExpiryDate?.toIso8601String(),
    };

    // Add reference_id (MongoDB ObjectId) and host_Emp_id (formatted like EMP-016)
    if (employeeIdForReference != null && employeeIdForReference.isNotEmpty) {
      payload['reference_id'] = employeeIdForReference;
    }
    
    if (formattedEmployeeId != null && formattedEmployeeId.isNotEmpty) {
      payload['host_Emp_id'] = formattedEmployeeId;
    }

    payload.removeWhere((key, value) => value == null || (value is String && value.isEmpty));

    try {
      await widget.vehicleService.createVehicle(
        vehicleData: payload,
        rcFile: _rcFile,
        dlFile: _dlFile,
        additionalDlFile: _additionalFile,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed to submit vehicle: $e');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _pickDate({
    required TextEditingController controller,
    required ValueChanged<DateTime> onSelected,
    DateTime? initialDate,
  }) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 20),
    );
    if (picked != null) {
      setState(() {
        onSelected(picked);
        controller.text = _vehicleDateFormat.format(picked);
      });
    }
  }

  Future<void> _pickFile(_VehicleAttachment type) async {
    // Show dialog to choose between camera, gallery, or file picker
    final String? source = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take Photo'),
              onTap: () => Navigator.of(ctx).pop('camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.of(ctx).pop('gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.upload_file),
              title: const Text('Upload File'),
              subtitle: const Text('PDF, JPG, PNG'),
              onTap: () => Navigator.of(ctx).pop('file'),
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

    File? selectedFile;

    if (source == 'camera' || source == 'gallery') {
      // Use ImagePicker for camera/gallery
      final ImageSource imageSource = source == 'camera' ? ImageSource.camera : ImageSource.gallery;
      try {
        final XFile? pickedFile = await _imagePicker.pickImage(
          source: imageSource,
          imageQuality: 85,
        );
        if (pickedFile != null) {
          selectedFile = File(pickedFile.path);
        }
      } catch (e) {
        _showSnack('Failed to pick image: $e');
        return;
      }
    } else if (source == 'file') {
      // Use FilePicker for file upload
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (result == null || result.files.isEmpty) return;
      final path = result.files.single.path;
      if (path == null) {
        _showSnack('Unable to read the selected file');
        return;
      }
      selectedFile = File(path);
    }

    if (selectedFile != null) {
      setState(() {
        if (type == _VehicleAttachment.rc) {
          _rcFile = selectedFile;
        } else if (type == _VehicleAttachment.dl) {
          _dlFile = selectedFile;
        } else {
          _additionalFile = selectedFile;
        }
      });
    }
  }


  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _fileLabel(File? file) {
    if (file == null) return 'No file selected';
    return file.path.split(RegExp(r'[\\/]')).last;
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
            left: 24,
            right: 24,
            top: 16,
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
                        'Register Vehicle',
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
                  'We will submit the vehicle for approval. Please ensure documents are valid and readable.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey),
                ),
                const SizedBox(height: 24),
                Text(
                  'Vehicle Information',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _vehicleNumberController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Vehicle Number',
                          hintText: 'e.g. MH12AB1234',
                        ),
                        validator: (value) {
                          final trimmed = value?.trim() ?? '';
                          if (trimmed.isEmpty) {
                            return 'Vehicle number is required';
                          }
                          if (trimmed.length < 6) {
                            return 'Enter a valid vehicle number';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      height: 48,
                      child: FilledButton.tonalIcon(
                        onPressed: (_isFetchingRc || _rcManualEntry) ? null : _fetchRcDetails,
                        icon: _isFetchingRc ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.search),
                        label: const Text('Fetch RC'),
                      ),
                    ),
                  ],
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    'Enter RC details manually',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  value: _rcManualEntry,
                  onChanged: (v) => setState(() => _rcManualEntry = v ?? false),
                ),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _vehicleCategoryController,
                  readOnly: !_rcManualEntry,
                  style: TextStyle(color: _rcManualEntry ? null : Colors.grey[700]),
                  decoration: InputDecoration(
                    labelText: 'Vehicle Category',
                    hintText: 'Car / Bike / Truck',
                    hintStyle: TextStyle(color: Colors.grey[500]),
                    filled: !_rcManualEntry,
                    fillColor: _rcManualEntry ? null : Colors.grey[200],
                    helperText: _rcManualEntry ? 'Type category' : 'This field will be fetched from RC',
                    helperStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rcNumberController,
                  readOnly: !_rcManualEntry,
                  style: TextStyle(color: _rcManualEntry ? null : Colors.grey[700]),
                  decoration: InputDecoration(
                    labelText: 'RC Number',
                    hintStyle: TextStyle(color: Colors.grey[500]),
                    filled: !_rcManualEntry,
                    fillColor: _rcManualEntry ? null : Colors.grey[200],
                    helperText: _rcManualEntry ? 'Enter RC number' : 'This field will be fetched from RC',
                    helperStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'RC number is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rcExpiryController,
                  readOnly: true,
                  style: TextStyle(color: _rcManualEntry ? null : Colors.grey[700]),
                  decoration: InputDecoration(
                    labelText: 'RC Valid Upto',
                    hintStyle: TextStyle(color: Colors.grey[500]),
                    filled: !_rcManualEntry,
                    fillColor: _rcManualEntry ? null : Colors.grey[200],
                    helperText: _rcManualEntry ? 'Tap to pick date' : 'This field will be fetched from RC',
                    helperStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                  onTap: _rcManualEntry
                      ? () => _pickDate(
                            controller: _rcExpiryController,
                            onSelected: (d) => _rcExpiryDate = d,
                            initialDate: _rcExpiryDate,
                          )
                      : null,
                  validator: (value) {
                    if ((value ?? '').isEmpty) {
                      return 'Select RC expiry date';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                Text(
                  'Insurance',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _insuranceCompanyController,
                  readOnly: !_rcManualEntry,
                  style: TextStyle(color: _rcManualEntry ? null : Colors.grey[700]),
                  decoration: InputDecoration(
                    labelText: 'Insurance Company',
                    hintStyle: TextStyle(color: Colors.grey[500]),
                    filled: !_rcManualEntry,
                    fillColor: _rcManualEntry ? null : Colors.grey[200],
                    helperText: _rcManualEntry ? 'Optional if not applicable' : 'This field will be fetched from RC',
                    helperStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _insurancePolicyController,
                  readOnly: !_rcManualEntry,
                  style: TextStyle(color: _rcManualEntry ? null : Colors.grey[700]),
                  decoration: InputDecoration(
                    labelText: 'Insurance Policy Number',
                    hintStyle: TextStyle(color: Colors.grey[500]),
                    filled: !_rcManualEntry,
                    fillColor: _rcManualEntry ? null : Colors.grey[200],
                    helperText: _rcManualEntry ? 'Optional if not applicable' : 'This field will be fetched from RC',
                    helperStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _insuranceValidController,
                  readOnly: true,
                  style: TextStyle(color: _rcManualEntry ? null : Colors.grey[700]),
                  decoration: InputDecoration(
                    labelText: 'Insurance Valid Upto',
                    hintStyle: TextStyle(color: Colors.grey[500]),
                    filled: !_rcManualEntry,
                    fillColor: _rcManualEntry ? null : Colors.grey[200],
                    helperText: _rcManualEntry ? 'Tap to pick date' : 'This field will be fetched from RC',
                    helperStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                  onTap: _rcManualEntry
                      ? () => _pickDate(
                            controller: _insuranceValidController,
                            onSelected: (d) => _insuranceExpiryDate = d,
                            initialDate: _insuranceExpiryDate,
                          )
                      : null,
                  validator: (value) {
                    if (_rcManualEntry) return null;
                    if ((value ?? '').isEmpty) {
                      return 'Select insurance expiry date';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                Text(
                  'Driver Information',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _ownerNameController,
                  readOnly: !_rcManualEntry,
                  style: TextStyle(color: _rcManualEntry ? null : Colors.grey[700]),
                  decoration: InputDecoration(
                    labelText: 'Owner Name',
                    hintStyle: TextStyle(color: Colors.grey[500]),
                    filled: !_rcManualEntry,
                    fillColor: _rcManualEntry ? null : Colors.grey[200],
                    helperText: _rcManualEntry ? 'Enter owner name' : 'This field will be fetched from RC',
                    helperStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'Owner name is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    'Enter driver / DL details manually',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  value: _dlManualEntry,
                  onChanged: (v) => setState(() => _dlManualEntry = v ?? false),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _driverDlController,
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [
                          UpperCaseTextFormatter(),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Driver License Number *',
                          hintText: 'Enter DL number',
                        ),
                        validator: (value) {
                          if ((value ?? '').trim().isEmpty) {
                            return 'DL number is required';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _driverDobController,
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'Driver DOB',
                          hintText: 'Select DOB (DD-MM-YYYY)',
                        ),
                        onTap: () async {
                          final now = DateTime.now();
                          final initialDate = _driverDobDate ??
                              DateTime(now.year - 25, now.month, now.day);
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: initialDate,
                            firstDate: DateTime(now.year - 80),
                            lastDate: now,
                          );
                          if (picked != null) {
                            setState(() {
                              _driverDobDate = picked;
                              _driverDobController.text =
                                  _vehicleDateFormat.format(picked);
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      height: 48,
                      child: FilledButton.tonalIcon(
                        onPressed: (_isFetchingDl || _dlManualEntry) ? null : _fetchDlDetails,
                        icon: _isFetchingDl ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.search),
                        label: const Text('Fetch DL'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _driverNameController,
                  readOnly: !_dlManualEntry,
                  style: TextStyle(color: _dlManualEntry ? null : Colors.grey[700]),
                  decoration: InputDecoration(
                    labelText: 'Driver Name',
                    hintStyle: TextStyle(color: Colors.grey[500]),
                    filled: !_dlManualEntry,
                    fillColor: _dlManualEntry ? null : Colors.grey[200],
                    helperText: _dlManualEntry ? 'Enter driver name' : 'This field will be fetched from DL',
                    helperStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'Driver name is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _dlExpiryController,
                  readOnly: true,
                  style: TextStyle(color: _dlManualEntry ? null : Colors.grey[700]),
                  decoration: InputDecoration(
                    labelText: 'DL Valid Upto',
                    hintStyle: TextStyle(color: Colors.grey[500]),
                    filled: !_dlManualEntry,
                    fillColor: _dlManualEntry ? null : Colors.grey[200],
                    helperText: _dlManualEntry ? 'Tap to pick date' : 'This field will be fetched from DL',
                    helperStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                  onTap: _dlManualEntry
                      ? () => _pickDate(
                            controller: _dlExpiryController,
                            onSelected: (d) => _dlExpiryDate = d,
                            initialDate: _dlExpiryDate,
                          )
                      : null,
                  validator: (value) {
                    if ((value ?? '').isEmpty) {
                      return 'DL expiry date is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                Text(
                  'Documents',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('RC Book'),
                  subtitle: Text(_fileLabel(_rcFile)),
                  trailing: OutlinedButton.icon(
                    onPressed: () => _pickFile(_VehicleAttachment.rc),
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Upload'),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Driver DL Photo'),
                  subtitle: Text(_fileLabel(_dlFile)),
                  trailing: OutlinedButton.icon(
                    onPressed: () => _pickFile(_VehicleAttachment.dl),
                    icon: const Icon(Icons.upload),
                    label: const Text('Upload'),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Additional Supporting Docs'),
                  subtitle: Text(_fileLabel(_additionalFile)),
                  trailing: OutlinedButton.icon(
                    onPressed: () => _pickFile(_VehicleAttachment.additional),
                    icon: const Icon(Icons.note_add_outlined),
                    label: const Text('Upload'),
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
                        : const Icon(Icons.save),
                    label: Text(_isSubmitting ? 'Submitting...' : 'Submit for approval'),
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

enum _VehicleAttachment { rc, dl, additional }

class _StatItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color, size: 32),
        const SizedBox(height: 8),
        Text(
          value,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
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
    return _vehicleDateFormat.format(value);
  }
  final parsed = DateTime.tryParse(value.toString());
  if (parsed == null) return value.toString();
  return _vehicleDateFormat.format(parsed);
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
