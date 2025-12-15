import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:shared_preferences/shared_preferences.dart';

import 'home_tab.dart';
import '../config/api_config.dart';
import '../services/notifications_service.dart';
import '../services/employee_service.dart';

class NotificationsTab extends StatefulWidget {
  const NotificationsTab({super.key});

  @override
  State<NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends State<NotificationsTab> {
  final NotificationsService _notificationsService = NotificationsService();
  List<Map<String, dynamic>> _notifications = [];
  bool _isLoading = true;
  String? _errorMessage;
  IO.Socket? _socket;
  bool _isRealtimeConnected = false;
  Timer? _reconnectTimer;
  static const int _maxRealtimeItems = 80;
  String? _currentEmployeeId;
  String? _userType;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    await _loadEmployeeInfo();
    await _loadNotifications();
    await _connectRealtimeFeed();
  }

  Future<void> _loadEmployeeInfo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userDataStr = prefs.getString('auth_user_data');
      if (userDataStr != null) {
        final userData = jsonDecode(userDataStr) as Map<String, dynamic>;
        _userType = userData['userType']?.toString();
        
        // Get employee_id from user data or fetch from API
        if (_userType == 'employee') {
          final userReferenceId = userData['user_reference_id']?.toString() ?? 
                                  userData['userEmpId']?.toString();
          
          if (userReferenceId != null) {
            // Fetch employee details to get employee_id
            try {
              final employeeService = EmployeeService();
              final employeeDetails = await employeeService.getEmployeeDetails(userReferenceId);
              _currentEmployeeId = employeeDetails['employee_id']?.toString();
              if (kDebugMode) {
                debugPrint('[Notifications] Loaded employee_id: $_currentEmployeeId');
              }
            } catch (e) {
              if (kDebugMode) {
                debugPrint('[Notifications] Error fetching employee details: $e');
              }
            }
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[Notifications] Error loading employee info: $e');
      }
    }
  }

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    _socket?.dispose();
    super.dispose();
  }

  Future<void> _loadNotifications() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final notifications = await _notificationsService.getNotificationsList();
      if (!mounted) return;
      setState(() {
        _notifications = notifications;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error loading notifications: ${e.toString()}';
      });
    }
  }

  Future<void> _connectRealtimeFeed() async {
    final socketUrl = ApiConfig.socketBaseUrl;
    try {
      _socket?.dispose();
      
      // Get auth token for socket connection (if needed by backend)
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      
      // Build socket options with optional auth
      final options = IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(5)
          .setReconnectionDelay(2000)
          .setTimeout(5000);
      
      // Add auth token as query parameter if available
      // Some Socket.IO servers accept auth via query params
      if (token != null && token.isNotEmpty) {
        options.setExtraHeaders({'Authorization': 'Bearer $token'});
      }
      
      _socket = IO.io(socketUrl, options.build());

      _socket!
        ..onConnect((_) {
          if (kDebugMode) {
            debugPrint('[Notifications] ✅ Connected to realtime feed at $socketUrl');
          }
          if (mounted) {
            setState(() => _isRealtimeConnected = true);
          }
        })
        ..onDisconnect((_) {
          if (kDebugMode) {
            debugPrint('[Notifications] ❌ Disconnected from realtime feed');
          }
          if (mounted) {
            setState(() => _isRealtimeConnected = false);
          }
          // Schedule reconnect on disconnect
          _scheduleReconnect();
        })
        ..onError((data) {
          if (kDebugMode) {
            debugPrint('[Notifications] ⚠️ Socket error: $data');
          }
          if (mounted) {
            setState(() => _isRealtimeConnected = false);
          }
          _scheduleReconnect();
        })
        ..onConnectError((data) {
          if (kDebugMode) {
            debugPrint('[Notifications] ⚠️ Connection error: $data');
          }
          if (mounted) {
            setState(() => _isRealtimeConnected = false);
          }
          _scheduleReconnect();
        })
        ..on('authorized_recognition',
            (data) => _handleRealtimeNotification(data, channel: 'authorized'))
        ..on(
          'unauthorized_detection',
          (data) => _handleRealtimeNotification(
            data,
            channel: 'unauthorized',
          ),
        )
        ..connect();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[Notifications] ❌ Failed to connect socket: $e');
      }
      if (mounted) {
        setState(() => _isRealtimeConnected = false);
      }
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted || _isRealtimeConnected) return;
      _connectRealtimeFeed();
    });
  }

  void _handleRealtimeNotification(
    dynamic payload, {
    required String channel,
  }) {
    final normalized = _normalizeRealtimePayload(payload, channel: channel);
    if (normalized == null) return;

    // Filter notifications for employees
    if (_userType == 'employee' && !_shouldShowNotification(normalized)) {
      if (kDebugMode) {
        final details = normalized['details'];
        final subjectName = details?['subject_name']?.toString() ?? 'Unknown';
        debugPrint('[Notifications] Filtered out notification for: $subjectName');
      }
      return;
    }
    
    if (kDebugMode) {
      final details = normalized['details'];
      final subjectName = details?['subject_name']?.toString() ?? 'Unknown';
      debugPrint('[Notifications] Realtime event received: channel=$channel, subject=$subjectName');
    }

    if (!mounted) return;
    setState(() {
      _notifications = [
        normalized,
        ..._notifications,
      ];
      if (_notifications.length > _maxRealtimeItems) {
        _notifications = _notifications.sublist(0, _maxRealtimeItems);
      }
    });
  }

  /// Check if notification should be shown to the current employee
  bool _shouldShowNotification(Map<String, dynamic> notification) {
    if (_userType != 'employee' || _currentEmployeeId == null) {
      // For non-employees or if employee_id not loaded, show all notifications
      return true;
    }

    final details = notification['details'] as Map<String, dynamic>?;
    if (details == null) return true;

    final attendeeType = details['attendee_type']?.toString();
    final attendeeId = details['attendee_id']?.toString();

    // Show employee's own attendance notifications
    if (attendeeType == 'employee' && attendeeId == _currentEmployeeId) {
      return true;
    }

    // For visitor notifications, check if employee is the host
    if (attendeeType == 'visitor') {
      final hostEmpId = details['host_Emp_id']?.toString();
      if (hostEmpId != null && hostEmpId == _currentEmployeeId) {
        return true; // Employee is the host of this visitor
      }
      // If host_Emp_id is not provided or doesn't match, don't show the notification
      return false;
    }

    // For other types (labour, etc.), don't show to regular employees
    return false;
  }

  Map<String, dynamic>? _normalizeRealtimePayload(
    dynamic payload, {
    required String channel,
  }) {
    if (payload == null) return null;
    Map<String, dynamic> data;
    if (payload is Map<String, dynamic>) {
      data = Map<String, dynamic>.from(payload);
    } else if (payload is Map) {
      data = payload.map((key, value) => MapEntry(key.toString(), value));
    } else {
      return null;
    }

    final subject = data['subject_name']?.toString().trim();
    final reason = data['reason']?.toString().trim();
    final camera = data['camera_name']?.toString().trim();
    // Backend sends timestamp in 'en-IN' format, try to parse it, fallback to ISO
    String timestampStr = data['create_date']?.toString() ?? 
                         data['detected_at']?.toString() ??
                         DateTime.now().toIso8601String();
    // Try to parse the timestamp, if it fails use current time
    String timestamp;
    try {
      // If it's already ISO format, use it as is
      DateTime.parse(timestampStr);
      timestamp = timestampStr;
    } catch (e) {
      // If parsing fails, convert to ISO format or use current time
      timestamp = DateTime.now().toIso8601String();
    }

    final bodyParts = <String>[];
    if (subject != null && subject.isNotEmpty) bodyParts.add(subject);
    if (camera != null && camera.isNotEmpty) bodyParts.add('Camera: $camera');
    if (reason != null && reason.isNotEmpty) bodyParts.add(reason);
    final body = bodyParts.isNotEmpty ? bodyParts.join('\n') : 'Live update';

    final title = channel == 'authorized'
        ? 'Authorized recognition'
        : 'Unauthorized detection';

    return {
      'title': title,
      'body': body,
      'timestamp': timestamp,
      'type': 'attendance',
      'category': channel,
      'source': 'socket',
      'details': data,
    };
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
            Text(_errorMessage!),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadNotifications,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadNotifications,
      child: ListView(
        children: [
          // Enhanced Header with Gradient (matching home_tab style)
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
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.notifications,
                        size: 32,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Notifications',
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _isRealtimeConnected 
                                ? 'Live updates active' 
                                : 'Realtime feed disconnected',
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                  color: Colors.white70,
                                ),
                          ),
                        ],
                      ),
                    ),
                    if (!_isRealtimeConnected)
                      IconButton(
                        icon: const Icon(Icons.refresh, color: Colors.white),
                        onPressed: _connectRealtimeFeed,
                        tooltip: 'Reconnect',
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Summary Card
          if (_notifications.isNotEmpty)
            HomeCard(
              title: 'Summary',
              child: Row(
                children: [
                  Expanded(
                    child: _StatItem(
                      label: 'Total',
                      value: '${_notifications.length}',
                      icon: Icons.notifications,
                      color: Colors.blue,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _StatItem(
                      label: 'Unread',
                      value: '${_notifications.length}',
                      icon: Icons.mark_email_unread,
                      color: Colors.orange,
                    ),
                  ),
                ],
              ),
            ),

          // Notifications List
          if (_notifications.isEmpty)
            HomeCard(
              title: 'Notifications',
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.notifications_none,
                      size: 64,
                      color: Colors.grey.withOpacity(0.5),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No notifications',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: Colors.grey,
                          ),
                    ),
                  ],
                ),
              ),
            )
          else
            ..._notifications.asMap().entries.map((entry) {
              final notification = entry.value;
              
              final title = notification['title'] ?? 
                           notification['message'] ?? 
                           notification['action'] ?? 
                           'Notification';
              final body = notification['body'] ?? 
                          notification['description'] ?? 
                          notification['details'] ?? 
                          'No description';
              final timestamp = notification['timestamp'] ?? 
                              notification['created_at'] ?? 
                              notification['date'];

              return HomeCard(
                title: title.toString(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: _getNotificationColor(notification).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _getNotificationColor(notification).withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _getNotificationColor(notification).withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              _getNotificationIcon(notification),
                              color: _getNotificationColor(notification),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  body.toString(),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                if (timestamp != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _formatTimestamp(timestamp),
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (notification['details']?['in_time'] != null)
                      Row(
                        children: [
                          const Icon(Icons.login, size: 16, color: Colors.green),
                          const SizedBox(width: 8),
                          Text(
                            'Check-in: ${_formatTime(notification['details']?['in_time'])}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    if (notification['details']?['out_time'] != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.logout, size: 16, color: Colors.orange),
                          const SizedBox(width: 8),
                          Text(
                            'Check-out: ${_formatTime(notification['details']?['out_time'])}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            }).toList(),
        ],
      ),
    );
  }

  String _formatTime(dynamic timeValue) {
    if (timeValue == null) return 'N/A';
    try {
      final date = DateTime.parse(timeValue.toString());
      return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    } catch (e) {
      return timeValue.toString();
    }
  }

  IconData _getNotificationIcon(Map<String, dynamic> notification) {
    final type = (notification['type'] ?? notification['category'] ?? '').toString().toLowerCase();
    if (type.contains('attendance')) return Icons.calendar_today;
    if (type.contains('vehicle')) return Icons.directions_car;
    if (type.contains('system')) return Icons.settings;
    if (type.contains('error')) return Icons.error;
    return Icons.notifications;
  }

  Color _getNotificationColor(Map<String, dynamic> notification) {
    final type = (notification['type'] ?? notification['category'] ?? '').toString().toLowerCase();
    if (type.contains('attendance')) return Colors.green;
    if (type.contains('vehicle')) return Colors.blue;
    if (type.contains('system')) return Colors.orange;
    if (type.contains('error')) return Colors.red;
    return Colors.grey;
  }

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return '';
    try {
      final date = DateTime.parse(timestamp.toString());
      final now = DateTime.now();
      final difference = now.difference(date);

      if (difference.inDays == 0) {
        if (difference.inHours == 0) {
          return '${difference.inMinutes} minutes ago';
        }
        return '${difference.inHours} hours ago';
      } else if (difference.inDays == 1) {
        return 'Yesterday';
      } else if (difference.inDays < 7) {
        return '${difference.inDays} days ago';
      } else {
        return '${date.day}/${date.month}/${date.year}';
      }
    } catch (e) {
      return timestamp.toString();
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
