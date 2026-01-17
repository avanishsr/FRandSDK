import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'push_notification_service.dart';
import 'auth_service.dart';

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
  Future<bool> _shouldShowNotification(String eventType, Map<String, dynamic> data) async {
    try {
      final authService = AuthService();
      
      // Check if currently logged in (has token)
      final token = await authService.getToken();
      final isLoggedIn = token != null && token.isNotEmpty;
      
      // Get user data (works even when logged out - uses last logged-in user)
      final userData = await authService.getUserData();
      
      // For unauthorized_detection, filter them out if they don't match the user
      if (eventType == 'unauthorized_detection') {
        final attendeeType = (data['attendee_type']?.toString() ?? '').toLowerCase();
        final subjectName = data['subject_name']?.toString() ?? '';
        final reason = data['reason']?.toString() ?? '';
        
        // Always filter out "Unknown" or "Unrecognized" unauthorized detections
        if (subjectName.toLowerCase() == 'unknown' || 
            reason.toLowerCase().contains('unrecognized')) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ❌ Unrecognized/Unknown unauthorized_detection - filtering out');
          }
          return false;
        }
        
        // If no user data at all (never logged in), filter out all unauthorized detections
        if (userData == null) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] No user data found, filtering out unauthorized_detection');
          }
          return false;
        }
        
        // If unauthorized_detection has no attendee_type, filter it out
        if (attendeeType.isEmpty) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ❌ Unauthorized detection without attendee_type - filtering out');
          }
          return false;
        }
      }
      
      // If no user data, show all other notifications (fallback for first-time users)
      if (userData == null) {
        if (kDebugMode) {
          debugPrint('[NotificationsService] No user data found, showing notification');
        }
        return true;
      }

      // Get logged-in (or last logged-in) employee ID (for visitor host matching)
      final loggedInEmployeeId = userData['user_reference_id']?.toString() ?? 
                                 userData['userReferenceId']?.toString() ??
                                 userData['userEmpId']?.toString();
      
      // Get employee FRS ID (for employee event matching)
      final employeeFrsId = userData['employee_frs_id']?.toString() ?? '';

      // Helper function to check if employee matches by FRS ID only
      bool _matchesEmployee(String? attendeeId, String? subjectFrsId, String? subjectName) {
        // Match by FRS ID only
        if (subjectFrsId != null && 
            subjectFrsId.isNotEmpty && 
            employeeFrsId.isNotEmpty) {
          return subjectFrsId == employeeFrsId;
        }
        
        return false;
      }

      // Helper function to check if visitor host matches
      bool _matchesVisitorHost(Map<String, dynamic> data) {
        final hostEmpId = data['host_Emp_id']?.toString() ?? 
                         data['host_emp_id']?.toString() ??
                         data['hostEmpId']?.toString() ??
                         '';
        
        if (hostEmpId.isEmpty) {
          // Check in raw data or appointment data
          final rawData = data['raw'] ?? data;
          if (rawData is Map) {
            final appointmentHostId = rawData['host_Emp_id']?.toString() ?? 
                                     rawData['host_emp_id']?.toString() ??
                                     '';
            return appointmentHostId == loggedInEmployeeId || 
                   appointmentHostId == userData['employee_id']?.toString();
          }
          return false;
        }
        
        return hostEmpId == loggedInEmployeeId || 
               hostEmpId == userData['employee_id']?.toString();
      }

      // Filter all event types that have attendee_type
      final attendeeType = (data['attendee_type']?.toString() ?? '').toLowerCase();
      final attendeeId = data['attendee_id']?.toString() ?? '';
      final subjectFrsId = data['subject_frs_id']?.toString() ?? '';
      final subjectName = data['subject_name']?.toString() ?? '';
      
      // For employee events, check if it matches logged-in employee by FRS ID only
      if (attendeeType == 'employee') {
        if (_matchesEmployee(attendeeId, subjectFrsId, subjectName)) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ✅ Employee event matches ${isLoggedIn ? "logged-in" : "last logged-in"} employee (FRS ID match)');
          }
          return true;
        }
        
        if (kDebugMode) {
          debugPrint('[NotificationsService] ❌ Employee event does not match (subject_frs_id: $subjectFrsId, employee_frs_id: $employeeFrsId)');
        }
        return false;
      }
      
      // For visitor events, check if logged-in employee is the host
      if (attendeeType == 'visitor') {
        if (_matchesVisitorHost(data)) {
          if (kDebugMode) {
            debugPrint('[NotificationsService] ✅ Visitor event matches ${isLoggedIn ? "logged-in" : "last logged-in"} employee as host');
          }
          return true;
        }
        
        if (kDebugMode) {
          debugPrint('[NotificationsService] ❌ Visitor event host does not match ${isLoggedIn ? "logged-in" : "last logged-in"} employee');
        }
        return false;
      }
      
      // For events without attendee_type, filter them out
      if (attendeeType.isEmpty) {
        if (kDebugMode) {
          debugPrint('[NotificationsService] ❌ Event has no attendee_type - filtering out');
        }
        return false;
      }
      
      // For other attendee types (labour, etc.), filter them out
      // Only employee and visitor events are shown
      if (kDebugMode) {
        debugPrint('[NotificationsService] ❌ Event has unsupported attendee_type: $attendeeType - filtering out');
      }
      return false;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NotificationsService] Error checking notification filter: $e');
      }
      // On error, show notification (fail open)
      return true;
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