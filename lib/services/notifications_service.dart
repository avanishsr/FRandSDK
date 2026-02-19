import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'push_notification_service.dart';
import 'auth_service.dart';
import 'employee_service.dart';

/// Service for managing real-time notifications via Socket.IO
class NotificationsService {
  IO.Socket? _socket;
  bool _isConnected = false;
  final List<Function(Map<String, dynamic>)> _listeners = [];
  Timer? _reconnectTimer;

  /// Get current connection status
  bool get isConnected => _isConnected;

  /// Connect to Socket.IO server
  Future<void> connect(String socketUrl) async {
    try {
      // Dispose existing connection if any
      disconnect();

      if (kDebugMode) {
        debugPrint('[NotificationsService] Connecting to $socketUrl');
      }

      _socket = IO.io(
        socketUrl,
        IO.OptionBuilder()
            .setTransports(['websocket'])
            .disableAutoConnect()
            .enableReconnection()
            .setReconnectionAttempts(999999) // Infinite reconnection attempts
            .setReconnectionDelay(2000)
            .setReconnectionDelayMax(10000)
            .setTimeout(5000)
            .build(),
      );

      _socket!
        ..onConnect((_) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ✅ Connected to Socket.IO');
          }
          _isConnected = true;
          _reconnectTimer?.cancel();
          _notifyListeners({'type': 'connection', 'status': 'connected'});
        })
        ..onDisconnect((_) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ❌ Disconnected from Socket.IO');
          }
          _isConnected = false;
          _notifyListeners({'type': 'connection', 'status': 'disconnected'});
        })
        ..onConnectError((error) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ⚠️ Connection error: $error');
          }
          _isConnected = false;
          _notifyListeners({'type': 'connection', 'status': 'error', 'error': error.toString()});
        })
        ..onError((error) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ⚠️ Socket error: $error');
          }
        })
        ..on('authorized_recognition', (data) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] 📨 Received authorized_recognition');
          }
          _handleNotification('authorized_recognition', data);
        })
        ..on('unauthorized_detection', (data) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] 📨 Received unauthorized_detection');
          }
          _handleNotification('unauthorized_detection', data);
        })
        ..on('recognized_detection', (data) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] 📨 Received recognized_detection');
          }
          _handleNotification('recognized_detection', data);
        })
        ..on('attendance_marked', (data) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] 📨 Received attendance_marked');
          }
          _handleNotification('attendance_marked', data);
        })
        ..connect();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NotificationsService] ❌ Failed to connect: $e');
      }
      _isConnected = false;
      _notifyListeners({'type': 'connection', 'status': 'error', 'error': e.toString()});
    }
  }

  /// Handle incoming notification
  void _handleNotification(String eventType, dynamic data) async {
    try {
      Map<String, dynamic> notificationData;
      
      if (data is Map<String, dynamic>) {
        notificationData = Map<String, dynamic>.from(data);
      } else if (data is Map) {
        notificationData = data.map((key, value) => MapEntry(key.toString(), value));
      } else {
        notificationData = {'raw': data.toString()};
      }

      // Filter notification based on logged-in employee
      final shouldShow = await _shouldShowNotification(eventType, notificationData);
      if (!shouldShow) {
        if (kDebugMode) {
          debugPrint('[NotificationsService] ⏭️ Notification filtered out (not relevant to logged-in employee)');
        }
        return;
      }

      // Normalize the notification payload
      final normalized = _normalizeNotification(eventType, notificationData);
      
      // Show push notification with sound
      _showPushNotification(normalized);
      
      // Notify all listeners
      _notifyListeners(normalized);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NotificationsService] Error handling notification: $e');
      }
    }
  }

  /// Check if notification should be shown based on logged-in employee
  /// STRICT FILTERING: Only shows notifications for logged-in employee matching by FRS ID only
  Future<bool> _shouldShowNotification(String eventType, Map<String, dynamic> data) async {
    try {
      final authService = AuthService();
      
      // Get user data (works even when logged out - uses last logged-in user)
      var userData = await authService.getUserData();
      
      // If no user data, filter out ALL notifications (no fallback)
      if (userData == null) {
        if (kDebugMode) {
          debugPrint('[NotificationsService] ❌ No user data found - filtering out notification');
        }
        return false;
      }

      // Get employee FRS ID (REQUIRED for matching)
      var employeeFrsId = userData['employee_frs_id']?.toString() ?? '';
      
      // If FRS ID is missing, try to fetch it from employee details
      if (employeeFrsId.isEmpty) {
        final userReferenceId = userData['user_reference_id']?.toString() ?? 
                               userData['userReferenceId']?.toString() ??
                               userData['userEmpId']?.toString();
        
        if (userReferenceId != null && userReferenceId.isNotEmpty) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ⚠️ employee_frs_id missing, fetching employee details...');
          }
          
          try {
            final employeeService = EmployeeService();
            final employeeDetails = await employeeService.getEmployeeDetails(userReferenceId);
            employeeFrsId = employeeDetails['employee_frs_id']?.toString() ?? '';
            
            // If found, save it back to userData for future use
            if (employeeFrsId.isNotEmpty) {
              userData['employee_frs_id'] = employeeFrsId;
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('auth_user_data', jsonEncode(userData));
              
              if (kDebugMode) {
                debugPrint('[NotificationsService] ✅ Fetched and saved employee_frs_id: $employeeFrsId');
              }
            }
          } catch (e) {
            if (kDebugMode) {
              debugPrint('[NotificationsService] ⚠️ Failed to fetch employee details: $e');
            }
          }
        }
      }
      
      // If still no FRS ID, filter out ALL notifications (no fallback)
      if (employeeFrsId.isEmpty) {
        if (kDebugMode) {
          debugPrint('[NotificationsService] ❌ No employee_frs_id found - filtering out notification');
        }
        return false;
      }

      // Get fields from notification
      final attendeeType = (data['attendee_type']?.toString() ?? '').toLowerCase();
      final subjectFrsId = data['subject_frs_id']?.toString() ?? '';
      
      // STRICT: Only show employee events, filter out ALL others (visitors, labour, etc.)
      if (attendeeType != 'employee') {
        if (kDebugMode) {
          debugPrint('[NotificationsService] ❌ Filtering out non-employee event (attendee_type: $attendeeType)');
        }
        return false;
      }
      
      // STRICT: Match ONLY by FRS ID (no fallbacks, no name matching, no employee ID matching)
      if (subjectFrsId.isNotEmpty && employeeFrsId.isNotEmpty) {
        if (subjectFrsId == employeeFrsId) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ✅ Employee event matches logged-in employee (FRS ID: $subjectFrsId)');
          }
          return true;
        } else {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ❌ Employee event does not match (subject_frs_id: $subjectFrsId, employee_frs_id: $employeeFrsId)');
          }
          return false;
        }
      }
      
      // If FRS ID is missing from notification, filter it out (no fallback)
      if (kDebugMode) {
        debugPrint('[NotificationsService] ❌ Employee event missing subject_frs_id - filtering out');
      }
      return false;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NotificationsService] ❌ Error checking notification filter: $e');
      }
      // On error, filter out (fail closed for security)
      return false;
    }
  }

  /// Normalize notification data to a consistent format
  Map<String, dynamic> _normalizeNotification(String eventType, Map<String, dynamic> data) {
    // Extract common fields
    final subjectName = data['subject_name']?.toString() ?? 'Unknown';
    final cameraName = data['camera_name']?.toString() ?? 'Unknown Camera';
    final reason = data['reason']?.toString() ?? '';
    final status = data['status']?.toString() ?? '';
    
    // Handle timestamp
    String timestampStr = data['create_date']?.toString() ?? 
                         data['detected_at']?.toString() ??
                         DateTime.now().toIso8601String();
    
    DateTime timestamp;
    try {
      timestamp = DateTime.parse(timestampStr);
    } catch (e) {
      timestamp = DateTime.now();
    }

    // Determine notification type and title
    String title;
    String type;
    
    if (eventType == 'authorized_recognition') {
      title = 'Authorized Recognition';
      type = 'authorized';
    } else if (eventType == 'unauthorized_detection') {
      title = 'Unauthorized Detection';
      type = 'unauthorized';
    } else if (eventType == 'recognized_detection') {
      title = 'Recognized Detection';
      type = 'recognized';
    } else if (eventType == 'attendance_marked') {
      title = 'Attendance Marked';
      type = 'attendance';
    } else {
      title = 'Notification';
      type = 'unknown';
    }

    // Build body text
    final bodyParts = <String>[];
    if (eventType == 'attendance_marked') {
      // Special handling for attendance_marked event
      final entryType = data['entry_type']?.toString() ?? 'attendance';
      if (subjectName.isNotEmpty && subjectName != 'Unknown') {
        bodyParts.add('$subjectName - ${entryType == 'in' ? 'Checked In' : 'Checked Out'}');
      } else {
        bodyParts.add('${entryType == 'in' ? 'Checked In' : 'Checked Out'}');
      }
      // Add location or other details if available
      final location = data['location']?.toString();
      if (location != null && location.isNotEmpty) {
        bodyParts.add('Location: $location');
      }
    } else {
      // Standard handling for other events
      if (subjectName.isNotEmpty && subjectName != 'Unknown') {
        bodyParts.add(subjectName);
      }
      if (cameraName.isNotEmpty && cameraName != 'Unknown Camera') {
        bodyParts.add('Camera: $cameraName');
      }
      if (reason.isNotEmpty) {
        bodyParts.add(reason);
      }
    }
    final body = bodyParts.isNotEmpty ? bodyParts.join('\n') : 'Live update';

    return {
      'id': '${eventType}_${timestamp.millisecondsSinceEpoch}',
      'title': title,
      'body': body,
      'timestamp': timestamp.toIso8601String(),
      'type': type,
      'eventType': eventType,
      'subject_name': subjectName,
      'camera_name': cameraName,
      'reason': reason,
      'status': status,
      'reference_image': data['reference_image']?.toString(),
      'detection_image': data['detection_image']?.toString() ?? data['image_best']?.toString(),
      'subject_group': data['subject_group']?.toString(),
      'raw': data,
    };
  }

  /// Add a listener for notifications
  void addListener(Function(Map<String, dynamic>) listener) {
    _listeners.add(listener);
  }

  /// Remove a listener
  void removeListener(Function(Map<String, dynamic>) listener) {
    _listeners.remove(listener);
  }

  /// Show push notification
  void _showPushNotification(Map<String, dynamic> notification) {
    try {
      final pushService = PushNotificationService();
      pushService.showNotification(
        title: notification['title']?.toString() ?? 'Notification',
        body: notification['body']?.toString() ?? 'New notification received',
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NotificationsService] Error showing push notification: $e');
      }
    }
  }

  /// Notify all listeners
  void _notifyListeners(Map<String, dynamic> data) {
    for (final listener in _listeners) {
      try {
        listener(data);
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[NotificationsService] Error in listener: $e');
        }
      }
    }
  }

  /// Disconnect from Socket.IO server
  void disconnect() {
    _reconnectTimer?.cancel();
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _isConnected = false;
  }

  /// Dispose resources
  void dispose() {
    disconnect();
    _listeners.clear();
  }
}