import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:intl/intl.dart';
import 'home_tab.dart';
import '../services/attendance_service.dart';
import '../services/employee_service.dart';
import '../services/auth_service.dart';
import '../utils/date_utils.dart' as DateUtil;
import '../utils/app_text_styles.dart';

class AttendanceTab extends StatefulWidget {
  const AttendanceTab({super.key});

  @override
  State<AttendanceTab> createState() => _AttendanceTabState();
}

abstract class AttendanceTabState extends State<AttendanceTab> {
  void refreshAttendance();
}

class _AttendanceTabState extends AttendanceTabState {

  final AttendanceService _attendanceService = AttendanceService();
  final EmployeeService _employeeService = EmployeeService();
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  CalendarFormat _calendarFormat = CalendarFormat.month;
  Map<DateTime, List<Map<String, dynamic>>> _attendanceEvents = {};
  List<Map<String, dynamic>> _selectedDayEvents = [];
  bool _isLoading = true;
  Map<String, dynamic>? _monthSummary;
  String? _employeeId;
  String? _employeeMongoId;

  @override
  void initState() {
    super.initState();
    _loadEmployeeAndAttendance();
  }

  // Public method to refresh attendance data
  void refreshAttendance() {
    _loadAttendanceData();
  }

  Future<void> _loadEmployeeAndAttendance() async {
    setState(() => _isLoading = true);
    try {
      // Get logged-in user's employee ID from auth service
      // The backend filters attendance by the logged-in user's employee_id automatically
      final authService = AuthService();
      final userData = await authService.getUserData();
      
      if (userData != null) {
        // Try to get employee reference ID from user data (Mongo _id)
        // Use the same fallbacks as HomeTab
        final userReferenceId = userData['user_reference_id']?.toString() ??
            userData['userReferenceId']?.toString() ??
            userData['userEmpId']?.toString();

        if (userReferenceId != null && userReferenceId.isNotEmpty) {
          _employeeMongoId = userReferenceId;
          try {
            final employeeDetails = await _employeeService.getEmployeeDetails(userReferenceId);
            _employeeId = employeeDetails['employee_id']?.toString();
          } catch (e) {
            // Fallback: try to get from employee list
            await _getEmployeeIdFromList();
          }
        } else {
          // Fallback: try to get from employee list
          await _getEmployeeIdFromList();
        }
      } else {
        // Fallback: try to get from employee list
        await _getEmployeeIdFromList();
      }

      await _loadAttendanceData();
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading employee data: ${e.toString()}')),
        );
      }
    }
  }

  Future<void> _getEmployeeIdFromList() async {
    // Fallback: Get employee ID from employee list (for backward compatibility)
    final employeeList = await _employeeService.getEmployeeList();
    if (employeeList.isNotEmpty) {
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
          return bDate.compareTo(aDate);
        } catch (e) {
          return 0;
        }
      });
      final employee = employeeList.first;
      _employeeId = (employee['employee_id'] ?? employee['_id']?.toString())?.toString();
      _employeeMongoId ??= employee['_id']?.toString();
    }
  }

  Future<void> _loadAttendanceData() async {
    try {
      if (_employeeMongoId == null || _employeeMongoId!.isEmpty) {
        throw Exception('Employee reference ID not found');
      }

      // Use the focused day's month instead of always using current month
      final focusedMonth = _focusedDay;

      // Fetch monthly attendance + summary from ReportsController
      final monthlyData = await _attendanceService.getEmployeeMonthlyAttendanceFromReports(
        employeeMongoId: _employeeMongoId!,
        month: focusedMonth,
      );

      // Build events map for calendar
      final events = <DateTime, List<Map<String, dynamic>>>{};
      final attendanceList = List<Map<String, dynamic>>.from(
        monthlyData['attendance'] ?? const [],
      );

      for (final record in attendanceList) {
        try {
          final dateStr = record['formatted_date']?.toString();
          if (dateStr == null || dateStr.isEmpty) continue;

          final date = DateTime.parse(dateStr);
          final dayKey = DateTime(date.year, date.month, date.day);

          final firstIn = record['formatted_first_in_time']?.toString();
          final lastOut = record['formatted_last_out_time']?.toString();

          String? inIso;
          String? outIso;
          if (firstIn != null && firstIn.isNotEmpty && firstIn != 'null') {
            inIso = '${dateStr}T$firstIn';
          }
          if (lastOut != null && lastOut.isNotEmpty && lastOut != 'null') {
            outIso = '${dateStr}T$lastOut';
          }

          events[dayKey] ??= [];
          events[dayKey]!.add({
            'in_time': inIso,
            'out_time': outIso,
            'date': dateStr,
            'subject_name': monthlyData['employee_name'] ?? '',
            'attendee_type': 'employee',
          });
        } catch (_) {
          continue;
        }
      }

      // Build month summary from reports data
      final presentDays = (monthlyData['total_working_days'] ?? 0) as int;
      final totalHoursRaw = monthlyData['total_hours_in_month'] ?? 0;
      final totalHours = (totalHoursRaw is num)
          ? totalHoursRaw.toDouble()
          : double.tryParse(totalHoursRaw.toString()) ?? 0.0;

      setState(() {
        _attendanceEvents = events;
        _monthSummary = {
          'present_days': presentDays,
          'total_hours': totalHours,
        };
        _updateSelectedDayEvents();
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        final errorMessage = e.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading attendance: $errorMessage'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  void _updateSelectedDayEvents() {
    final selected = DateTime(_selectedDay.year, _selectedDay.month, _selectedDay.day);
    _selectedDayEvents = _attendanceEvents[selected] ?? [];
  }

  List<Map<String, dynamic>> _getEventsForDay(DateTime day) {
    final key = DateTime(day.year, day.month, day.day);
    return _attendanceEvents[key] ?? [];
  }

  Color _getDayColor(DateTime day) {
    final events = _getEventsForDay(day);
    // Only two states:
    // - Present (any attendance data)  -> Green
    // - No data                        -> Grey
    if (events.isEmpty) return Colors.grey;
    return Colors.green;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _loadAttendanceData,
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
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.calendar_month,
                        size: 32,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Attendance Calendar',
                      style: AppTextStyles.screenTitle(context).copyWith(
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DateFormat('MMMM yyyy').format(_focusedDay),
                      style: AppTextStyles.subtitle(context).copyWith(
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Month Summary Card
          if (_monthSummary != null)
            HomeCard(
              title: 'This Month Summary',
              child: Row(
                children: [
                  Expanded(
                    child: _StatItem(
                      label: 'Present Days',
                      value: '${_monthSummary!['present_days'] ?? 0}',
                      icon: Icons.calendar_today,
                      color: Colors.green,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _StatItem(
                      label: 'Total Hours',
                      value: '${(_monthSummary!['total_hours'] ?? 0.0).toStringAsFixed(1)}h',
                      icon: Icons.access_time,
                      color: Colors.blue,
                    ),
                  ),
                ],
              ),
            ),
          
          // Calendar View
          HomeCard(
            title: 'Attendance Calendar',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 400, // Set explicit height to ensure all weeks are visible
                  child: TableCalendar<Map<String, dynamic>>(
                    firstDay: DateTime.utc(2020, 1, 1),
                    lastDay: DateTime.utc(2030, 12, 31),
                    focusedDay: _focusedDay,
                    selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                    calendarFormat: _calendarFormat,
                    eventLoader: _getEventsForDay,
                    startingDayOfWeek: StartingDayOfWeek.monday,
                    sixWeekMonthsEnforced: true, // Always show 6 weeks to ensure all days are visible
                  calendarStyle: CalendarStyle(
                    outsideDaysVisible: true, // Show days from adjacent months to complete the grid
                    todayDecoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.5),
                      shape: BoxShape.circle,
                    ),
                    selectedDecoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                    markerDecoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    markersMaxCount: 1,
                    markerSize: 6,
                    markerMargin: const EdgeInsets.symmetric(horizontal: 0.5),
                  ),
                  calendarBuilders: CalendarBuilders(
                    defaultBuilder: (context, date, events) {
                      final color = _getDayColor(date);
                      final isCurrentMonth = date.month == _focusedDay.month;
                      return Container(
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isCurrentMonth 
                              ? color.withOpacity(0.2)
                              : Colors.transparent,
                          border: Border.all(
                            color: isCurrentMonth ? color : Colors.grey.withOpacity(0.3),
                            width: isCurrentMonth ? 1.5 : 1,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '${date.day}',
                            style: TextStyle(
                              color: isCurrentMonth ? color : Colors.grey.withOpacity(0.5),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    },
                    todayBuilder: (context, date, events) {
                      final isCurrentMonth = date.month == _focusedDay.month;
                      return Container(
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.blue.withOpacity(isCurrentMonth ? 0.3 : 0.1),
                          border: Border.all(
                            color: Colors.blue,
                            width: 2,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '${date.day}',
                            style: TextStyle(
                              color: isCurrentMonth ? Colors.blue : Colors.grey.withOpacity(0.5),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    },
                    selectedBuilder: (context, date, events) {
                      final isCurrentMonth = date.month == _focusedDay.month;
                      return Container(
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isCurrentMonth 
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.primary.withOpacity(0.5),
                          border: Border.all(
                            color: _getDayColor(date),
                            width: 2,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '${date.day}',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    },
                    outsideBuilder: (context, date, events) {
                      // Style for days outside current month
                      return Container(
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.transparent,
                          border: Border.all(
                            color: Colors.grey.withOpacity(0.2),
                            width: 1,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '${date.day}',
                            style: TextStyle(
                              color: Colors.grey.withOpacity(0.4),
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  headerStyle: HeaderStyle(
                    formatButtonVisible: false, // Hide format button - only show month view
                    titleCentered: true,
                  ),
                  onDaySelected: (selectedDay, focusedDay) {
                    setState(() {
                      _selectedDay = selectedDay;
                      _focusedDay = focusedDay;
                      _updateSelectedDayEvents();
                    });
                  },
                  onPageChanged: (focusedDay) {
                    setState(() {
                      _focusedDay = focusedDay;
                      _isLoading = true; // Show loader when changing month
                    });
                    // Load data for new month when page changes
                    _loadAttendanceData();
                  },
                  ),
                ),
              const SizedBox(height: 16),
                // Legend (only Present / No Data)
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: const [
                    _LegendDot(color: Colors.green, label: 'Present'),
                    _LegendDot(color: Colors.grey, label: 'No Data'),
                  ],
                ),
              ],
            ),
          ),

          // Selected Day Details
          HomeCard(
            title: 'Details for ${DateFormat('EEEE, MMMM d, yyyy').format(_selectedDay)}',
            child: _selectedDayEvents.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.event_busy,
                          size: 48,
                          color: Colors.grey.withOpacity(0.5),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No attendance recorded for this day',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodyMedium(context).copyWith(
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: _selectedDayEvents.map((event) {
                      // Any attendance on the day is treated as Present (green)
                      const Color presentColor = Colors.green;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: presentColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: presentColor.withOpacity(0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: presentColor.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.check_circle,
                                color: presentColor,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    event['subject_name'] ?? 'Unknown',
                                    style: AppTextStyles.cardTitle(context),
                                  ),
                                  const SizedBox(height: 6),
                                  if (event['in_time'] != null)
                                    Row(
                                      children: [
                                        const Icon(Icons.login, size: 14, color: Colors.green),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Check-in: ${_formatTime(event['in_time'])}',
                                          style: AppTextStyles.bodySmall(context),
                                        ),
                                      ],
                                    ),
                                  if (event['out_time'] != null) ...[
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        const Icon(Icons.logout, size: 14, color: Colors.green),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Check-out: ${_formatTime(event['out_time'])}',
                                          style: AppTextStyles.bodySmall(context),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  String _formatTime(dynamic timeValue) {
    // Use DateUtils to convert UTC to IST and format
    return DateUtil.DateUtils.formatTimeInIst(timeValue);
  }
}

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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 32),
          const SizedBox(height: 8),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
      const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
