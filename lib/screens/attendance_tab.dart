import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'home_tab.dart';
import '../services/attendance_service.dart';
import '../services/employee_service.dart';
import '../config/api_config.dart';
import '../services/auth_headers.dart';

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
      // Get current employee ID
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

  Future<void> _loadAttendanceData() async {
    try {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, 1);
      final end = DateTime(now.year, now.month + 1, 0);
      
      // Fetch attendance records for the entire month
      final events = <DateTime, List<Map<String, dynamic>>>{};
      
      // Fetch attendance list for each day in the month
      for (var day = start; day.isBefore(end) || day.isAtSameMomentAs(end); day = day.add(const Duration(days: 1))) {
        try {
          final dateStr = DateFormat('yyyy-MM-dd').format(day);
          
          // Fetch attendance list for this date
          final headers = await AuthHeaders.jsonHeaders();
          final response = await http.get(
            Uri.parse(ApiConfig.mobileAttendanceList(date: dateStr)),
            headers: headers,
          );

          if (response.statusCode == 200) {
            final data = jsonDecode(response.body);
            List<Map<String, dynamic>> attendanceList = [];
            
            if (data is List) {
              attendanceList = List<Map<String, dynamic>>.from(data);
            } else if (data is Map && data['data'] != null) {
              attendanceList = List<Map<String, dynamic>>.from(data['data']);
            }

            // Filter by employee_id if provided
            if (_employeeId != null && _employeeId!.isNotEmpty) {
              attendanceList = attendanceList.where((record) {
                final recordEmployeeId = record['attendee_id']?.toString() ?? 
                                       record['employee_id']?.toString() ?? '';
                return recordEmployeeId == _employeeId;
              }).toList();
            }

            // Process filtered records for this day
            if (attendanceList.isNotEmpty) {
              final dayKey = DateTime(day.year, day.month, day.day);
              final dayRecords = <Map<String, dynamic>>[];
              
              for (var record in attendanceList) {
                dayRecords.add({
                  'in_time': record['in_time'],
                  'out_time': record['out_time'],
                  'date': record['date'],
                  'subject_name': record['subject_name'],
                  'attendee_type': record['attendee_type'] ?? 'employee',
                });
              }
              
              if (dayRecords.isNotEmpty) {
                events[dayKey] = dayRecords;
              }
            }
          }
        } catch (e) {
          // Skip days with errors, continue to next day
          continue;
        }
      }

      // Get month summary filtered by employee
      final summary = await _attendanceService.getMonthSummary(null, _employeeId);

      setState(() {
        _attendanceEvents = events;
        _monthSummary = summary;
        _updateSelectedDayEvents();
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading attendance: ${e.toString()}')),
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
    if (events.isEmpty) return Colors.grey;
    
    // Check if has both in and out time
    bool hasIn = false;
    bool hasOut = false;
    
    for (var event in events) {
      if (event['in_time'] != null) hasIn = true;
      if (event['out_time'] != null) hasOut = true;
    }
    
    if (hasIn && hasOut) return Colors.green;
    if (hasIn || hasOut) return Colors.orange;
    return Colors.red;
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
                padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Container(
                      padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.calendar_month,
                        size: 48,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Attendance Calendar',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('MMMM yyyy').format(_focusedDay),
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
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
              children: [
                TableCalendar<Map<String, dynamic>>(
                  firstDay: DateTime.utc(2020, 1, 1),
                  lastDay: DateTime.utc(2030, 12, 31),
                  focusedDay: _focusedDay,
                  selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
                  calendarFormat: _calendarFormat,
                  eventLoader: _getEventsForDay,
                  startingDayOfWeek: StartingDayOfWeek.monday,
                  calendarStyle: CalendarStyle(
                    outsideDaysVisible: false,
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
                  headerStyle: HeaderStyle(
                    formatButtonVisible: true,
                    titleCentered: true,
                    formatButtonShowsNext: false,
                    formatButtonDecoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    formatButtonTextStyle: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  onDaySelected: (selectedDay, focusedDay) {
                    setState(() {
                      _selectedDay = selectedDay;
                      _focusedDay = focusedDay;
                      _updateSelectedDayEvents();
                    });
                  },
                  onFormatChanged: (format) {
                    setState(() => _calendarFormat = format);
                  },
                  onPageChanged: (focusedDay) {
                    setState(() => _focusedDay = focusedDay);
                    // Load data for new month when page changes
                    if (focusedDay.month != DateTime.now().month || focusedDay.year != DateTime.now().year) {
                      _loadAttendanceData();
                    }
                  },
                  calendarBuilders: CalendarBuilders(
                    defaultBuilder: (context, date, events) {
                      final color = _getDayColor(date);
                      return Container(
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color.withOpacity(0.2),
                          border: Border.all(
                            color: color,
                            width: 1.5,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '${date.day}',
                            style: TextStyle(
                              color: color,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    },
                    todayBuilder: (context, date, events) {
                      return Container(
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.blue.withOpacity(0.3),
                          border: Border.all(
                            color: Colors.blue,
                            width: 2,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '${date.day}',
                            style: const TextStyle(
                              color: Colors.blue,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    },
                    selectedBuilder: (context, date, events) {
                      return Container(
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Theme.of(context).colorScheme.primary,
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
                  ),
              ),
              const SizedBox(height: 16),
                // Legend
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: const [
                    _LegendDot(color: Colors.green, label: 'Full Day'),
                    _LegendDot(color: Colors.orange, label: 'Partial'),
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
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                color: Colors.grey,
                              ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: _selectedDayEvents.map((event) {
                      final hasBoth = event['in_time'] != null && event['out_time'] != null;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: (hasBoth ? Colors.green : Colors.orange).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (hasBoth ? Colors.green : Colors.orange).withOpacity(0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: (hasBoth ? Colors.green : Colors.orange).withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                hasBoth ? Icons.check_circle : Icons.access_time,
                                color: hasBoth ? Colors.green : Colors.orange,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    event['subject_name'] ?? 'Unknown',
                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                  ),
                                  const SizedBox(height: 8),
                                  if (event['in_time'] != null)
                                    Row(
                                      children: [
                                        const Icon(Icons.login, size: 16, color: Colors.green),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Check-in: ${_formatTime(event['in_time'])}',
                                          style: Theme.of(context).textTheme.bodyMedium,
                                        ),
                                      ],
                                    ),
                                  if (event['out_time'] != null) ...[
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        const Icon(Icons.logout, size: 16, color: Colors.orange),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Check-out: ${_formatTime(event['out_time'])}',
                                          style: Theme.of(context).textTheme.bodyMedium,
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
    if (timeValue == null) return 'N/A';
    try {
      final date = DateTime.parse(timeValue.toString());
      return DateFormat('hh:mm a').format(date);
    } catch (e) {
      return timeValue.toString();
    }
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
