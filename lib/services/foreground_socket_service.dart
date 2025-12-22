import 'dart:async';
import 'dart:ui';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';

/// Foreground service that keeps Socket.io connection alive
class ForegroundSocketService {
  static final ForegroundSocketService _instance = ForegroundSocketService._internal();
  factory ForegroundSocketService() => _instance;
  ForegroundSocketService._internal();

  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  bool _isServiceRunning = false;

  /// Initialize the foreground service
  Future<void> initialize() async {
    final service = FlutterBackgroundService();

    // Initialize local notifications for foreground service
    await _initializeNotifications();

    // Create Android notification channel
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'fr_secure_foreground',
      'FR Secure Background Service',
      description: 'Keeps Socket.io connection alive for real-time attendance notifications',
      importance: Importance.low, // Low importance to minimize notification visibility
    );

    await _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: false,
        isForegroundMode: true,
        notificationChannelId: 'fr_secure_foreground',
        initialNotificationTitle: 'FR Secure',
        initialNotificationContent: 'Keeping connection alive',
        foregroundServiceNotificationId: 888,
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: onStart,
        onBackground: onIosBackground,
      ),
    );
  }

  /// Start the foreground service and connect to Socket.io
  Future<void> startService() async {
    try {
      final service = FlutterBackgroundService();
      final isRunning = await service.isRunning();
      
      if (!isRunning) {
        await service.startService();
        _isServiceRunning = true;
        // Store flag that service should be running
        await _setServiceShouldRun(true);
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ✅ Service started');
        }
      } else {
        _isServiceRunning = true;
        await _setServiceShouldRun(true);
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] Service was already running');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ❌ Failed to start service: $e');
      }
      _isServiceRunning = false;
      await _setServiceShouldRun(false);
    }
  }

  /// Check if service should be running and restart if needed
  Future<void> ensureServiceRunning() async {
    try {
      final service = FlutterBackgroundService();
      
      // Add timeout to prevent hanging
      final isRunning = await service
          .isRunning()
          .timeout(
            const Duration(seconds: 2),
            onTimeout: () {
              if (kDebugMode) {
                debugPrint('[ForegroundSocketService] isRunning() timeout');
              }
              return false; // Default to false on timeout
            },
          );
      
      final shouldRun = await _getServiceShouldRun()
          .timeout(
            const Duration(seconds: 1),
            onTimeout: () {
              if (kDebugMode) {
                debugPrint('[ForegroundSocketService] _getServiceShouldRun() timeout');
              }
              return false; // Default to false on timeout
            },
          );
      
      if (shouldRun && !isRunning) {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] Service should be running but is not. Restarting...');
        }
        await startService().timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            if (kDebugMode) {
              debugPrint('[ForegroundSocketService] startService() timeout');
            }
          },
        ).catchError((e) {
          if (kDebugMode) {
            debugPrint('[ForegroundSocketService] startService() error: $e');
          }
        });
      } else if (isRunning) {
        _isServiceRunning = true;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] Error checking service status: $e');
      }
    }
  }

  /// Store flag indicating service should be running
  Future<void> _setServiceShouldRun(bool shouldRun) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('foreground_service_should_run', shouldRun);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] Error saving service flag: $e');
      }
    }
  }

  /// Get flag indicating service should be running
  Future<bool> _getServiceShouldRun() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('foreground_service_should_run') ?? false;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] Error reading service flag: $e');
      }
      return false;
    }
  }

  /// Stop the foreground service
  Future<void> stopService() async {
    try {
      final service = FlutterBackgroundService();
      final isRunning = await service.isRunning();
      
      if (isRunning) {
        service.invoke("stop");
        _isServiceRunning = false;
        await _setServiceShouldRun(false);
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ✅ Service stopped');
        }
      } else {
        _isServiceRunning = false;
        await _setServiceShouldRun(false);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ❌ Failed to stop service: $e');
      }
    }
  }

  /// Check if service is running
  bool get isRunning => _isServiceRunning;

  /// Initialize local notifications
  Future<void> _initializeNotifications() async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    _notifications.initialize(initSettings);
  }

  /// Show notification when attendance is marked
  Future<void> _showAttendanceNotification(Map<String, dynamic> data) async {
    try {
      final subjectName = data['subject_name']?.toString() ?? 'Unknown';
      final entryType = data['entry_type']?.toString() ?? 'attendance';
      final timestamp = data['timestamp']?.toString() ?? '';
      
      String title = 'Attendance Marked';
      String body = '$subjectName - ${entryType == 'in' ? 'Checked In' : 'Checked Out'}';
      if (timestamp.isNotEmpty) {
        body += '\n$timestamp';
      }

      const androidDetails = AndroidNotificationDetails(
        'fr_secure_attendance',
        'Attendance Notifications',
        channelDescription: 'Notifications when attendance is marked',
        importance: Importance.high,
        priority: Priority.high,
        showWhen: true,
        enableVibration: true,
        playSound: true,
      );

      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _notifications.show(
        DateTime.now().millisecondsSinceEpoch % 100000,
        title,
        body,
        notificationDetails,
      );

      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] 📤 Attendance notification shown: $title');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ❌ Error showing notification: $e');
      }
    }
  }
}

/// Background task handler (runs in isolate)
@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  if (service is AndroidServiceInstance) {
    service.on('setAsForeground').listen((event) {
      service.setAsForegroundService();
    });

    service.on('setAsBackground').listen((event) {
      service.setAsBackgroundService();
    });
  }

  service.on('stop').listen((event) {
    service.stopSelf();
  });

  // Initialize Socket.io connection
  IO.Socket? socket;
  bool isConnected = false;

  try {
    if (kDebugMode) {
      debugPrint('[ForegroundSocketService] 🔌 Connecting to Socket.io...');
    }

    socket = IO.io(
      ApiConfig.socketBaseUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(999999)
          .setReconnectionDelay(2000)
          .setReconnectionDelayMax(10000)
          .setTimeout(5000)
          .build(),
    );

    socket
      ..onConnect((_) {
        isConnected = true;
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ✅ Socket.io connected');
        }
        if (service is AndroidServiceInstance) {
          service.setForegroundNotificationInfo(
            title: "FR Secure",
            content: "Connected - Receiving notifications",
          );
        }
      })
      ..onDisconnect((_) {
        isConnected = false;
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ❌ Socket.io disconnected');
        }
        if (service is AndroidServiceInstance) {
          service.setForegroundNotificationInfo(
            title: "FR Secure",
            content: "Disconnected - Reconnecting...",
          );
        }
      })
      ..onConnectError((error) {
        isConnected = false;
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ⚠️ Connection error: $error');
        }
      })
      ..onError((error) {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ⚠️ Socket error: $error');
        }
      })
      // Listen for attendance_marked event
      ..on('attendance_marked', (data) async {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] 📨 Received attendance_marked: $data');
        }
        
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
          final shouldShow = await _shouldShowNotificationInIsolate('attendance_marked', notificationData);
          if (!shouldShow) {
            if (kDebugMode) {
              debugPrint('[ForegroundSocketService] ⏭️ Notification filtered out (not relevant to logged-in employee)');
            }
            return;
          }

          // Show notification
          _showNotificationInIsolate('attendance_marked', notificationData);
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[ForegroundSocketService] Error handling attendance_marked: $e');
          }
        }
      })
      // Also listen for other events with filtering
      ..on('authorized_recognition', (data) async {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] 📨 Received authorized_recognition: $data');
        }
        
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
          final shouldShow = await _shouldShowNotificationInIsolate('authorized_recognition', notificationData);
          if (!shouldShow) {
            if (kDebugMode) {
              debugPrint('[ForegroundSocketService] ⏭️ authorized_recognition filtered out');
            }
            return;
          }

          // Show notification if it passes filter
          _showNotificationInIsolate('authorized_recognition', notificationData);
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[ForegroundSocketService] Error handling authorized_recognition: $e');
          }
        }
      })
      ..on('unauthorized_detection', (data) async {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] 📨 Received unauthorized_detection: $data');
        }
        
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
          final shouldShow = await _shouldShowNotificationInIsolate('unauthorized_detection', notificationData);
          if (!shouldShow) {
            if (kDebugMode) {
              debugPrint('[ForegroundSocketService] ⏭️ unauthorized_detection filtered out');
            }
            return;
          }

          // Show notification if it passes filter
          _showNotificationInIsolate('unauthorized_detection', notificationData);
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[ForegroundSocketService] Error handling unauthorized_detection: $e');
          }
        }
      })
      ..on('recognized_detection', (data) async {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] 📨 Received recognized_detection: $data');
        }
        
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
          final shouldShow = await _shouldShowNotificationInIsolate('recognized_detection', notificationData);
          if (!shouldShow) {
            if (kDebugMode) {
              debugPrint('[ForegroundSocketService] ⏭️ recognized_detection filtered out');
            }
            return;
          }

          // Show notification if it passes filter
          _showNotificationInIsolate('recognized_detection', notificationData);
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[ForegroundSocketService] Error handling recognized_detection: $e');
          }
        }
      })
      ..connect();

    // Keep the service alive
    bool shouldStop = false;
    service.on('stop').listen((event) {
      shouldStop = true;
    });

    Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (shouldStop) {
        timer.cancel();
        socket?.disconnect();
        socket?.dispose();
        return;
      }

      if (service is AndroidServiceInstance) {
        if (await service.isForegroundService()) {
          service.setForegroundNotificationInfo(
            title: "FR Secure",
            content: isConnected 
                ? "Connected - Receiving notifications" 
                : "Connecting...",
          );
        }
      }
    });
  } catch (e) {
    if (kDebugMode) {
      debugPrint('[ForegroundSocketService] ❌ Failed to initialize Socket.io: $e');
    }
  }
}

/// Check if notification should be shown in isolate
Future<bool> _shouldShowNotificationInIsolate(String eventType, Map<String, dynamic> data) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final userDataJson = prefs.getString('auth_user_data');
    
    if (userDataJson == null || userDataJson.isEmpty) {
      // If no user data, show all notifications (fallback)
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] No user data found, showing notification');
      }
      return true;
    }

    Map<String, dynamic> userData;
    try {
      userData = jsonDecode(userDataJson) as Map<String, dynamic>;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] Error parsing user data: $e');
      }
      return true; // Fail open
    }

    // Get logged-in employee ID and name
    final loggedInEmployeeId = userData['user_reference_id']?.toString() ?? 
                               userData['userReferenceId']?.toString() ??
                               userData['userEmpId']?.toString() ??
                               '';
    
    // Get logged-in employee name (try multiple possible field names)
    final loggedInEmployeeName = (userData['userName']?.toString() ?? 
                                  userData['employee_name']?.toString() ?? 
                                  userData['name']?.toString() ?? '').trim();
    
    if (loggedInEmployeeId.isEmpty) {
      // If no employee ID, show all notifications (fallback)
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] No employee ID found, showing notification');
      }
      return true;
    }

    // Helper function to check if employee matches by ID or name
    bool matchesEmployee(String? attendeeId, String? subjectFrsId, String? subjectName) {
      final userEmployeeId = userData['employee_id']?.toString() ?? '';
      final employeeFrsId = userData['employee_frs_id']?.toString() ?? '';
      
      // Match by ID
      bool matchesById = attendeeId == loggedInEmployeeId || 
                        attendeeId == userEmployeeId ||
                        (subjectFrsId != null && subjectFrsId.isNotEmpty && subjectFrsId == employeeFrsId);
      
      // Match by name (case-insensitive, trimmed)
      bool matchesByName = false;
      if (subjectName != null && subjectName.isNotEmpty && loggedInEmployeeName.isNotEmpty) {
        final normalizedSubjectName = subjectName.trim().toLowerCase();
        final normalizedEmployeeName = loggedInEmployeeName.toLowerCase();
        matchesByName = normalizedSubjectName == normalizedEmployeeName;
      }
      
      return matchesById || matchesByName;
    }

    // Helper function to check if visitor host matches
    bool matchesVisitorHost(Map<String, dynamic> data) {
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
    
    // For employee events, check if it matches logged-in employee by ID or name
    if (attendeeType == 'employee') {
      if (matchesEmployee(attendeeId.isNotEmpty ? attendeeId : null, 
                          subjectFrsId.isNotEmpty ? subjectFrsId : null,
                          subjectName.isNotEmpty ? subjectName : null)) {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ✅ Employee event matches logged-in employee (ID or name match)');
        }
        return true;
      }
      
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ❌ Employee event does not match (attendee_id: $attendeeId, subject_name: $subjectName)');
      }
      return false;
    }
    
    // For visitor events, check if logged-in employee is the host
    if (attendeeType == 'visitor') {
      if (matchesVisitorHost(data)) {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ✅ Visitor event matches logged-in employee as host');
        }
        return true;
      }
      
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ❌ Visitor event host does not match logged-in employee');
      }
      return false;
    }
    
    // For events without attendee_type, try to match by subject_name
    if (attendeeType.isEmpty) {
      // For unauthorized_detection without attendee_type, it's usually an unrecognized face
      // These should be filtered out as they're not relevant to any specific employee
      if (eventType == 'unauthorized_detection') {
        final reason = data['reason']?.toString() ?? '';
        
        // If it's "Unknown" or "Unrecognized", filter it out
        if (subjectName.toLowerCase() == 'unknown' || 
            reason.toLowerCase().contains('unrecognized')) {
          if (kDebugMode) {
            debugPrint('[ForegroundSocketService] ❌ Unrecognized/Unknown unauthorized_detection - filtering out');
          }
          return false;
        }
      }
      
      // Try to match by subject_name if it matches the logged-in employee's name
      if (subjectName.isNotEmpty && loggedInEmployeeName.isNotEmpty) {
        final normalizedSubjectName = subjectName.trim().toLowerCase();
        final normalizedEmployeeName = loggedInEmployeeName.toLowerCase();
        if (normalizedSubjectName == normalizedEmployeeName) {
          if (kDebugMode) {
            debugPrint('[ForegroundSocketService] ✅ Event matches logged-in employee by name: $subjectName');
          }
          return true;
        }
      }
      
      // For other events without attendee_type, filter them out by default
      // (they're not associated with any specific employee/visitor)
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ❌ Event has no attendee_type and name does not match - filtering out');
      }
      return false;
    }
    
    // For other attendee types (labour, etc.), show all for now
    return true;
  } catch (e) {
    if (kDebugMode) {
      debugPrint('[ForegroundSocketService] Error checking notification filter: $e');
    }
    // On error, show notification (fail open)
    return true;
  }
}

/// Show notification from isolate (generic for all event types)
void _showNotificationInIsolate(String eventType, Map<String, dynamic> data) {
  // Initialize notifications in isolate
  final FlutterLocalNotificationsPlugin notifications = FlutterLocalNotificationsPlugin();
  
  // Initialize Android notification channel
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'fr_secure_attendance',
    'Attendance Notifications',
    description: 'Notifications when attendance is marked',
    importance: Importance.high,
  );
  
  notifications
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);
  
  // Build title and body based on event type
  String title;
  String body;
  
  if (eventType == 'attendance_marked') {
    final subjectName = data['subject_name']?.toString() ?? 'Unknown';
    final entryType = data['entry_type']?.toString() ?? 'attendance';
    final timestamp = data['timestamp']?.toString() ?? '';
    
    title = 'Attendance Marked';
    body = '$subjectName - ${entryType == 'in' ? 'Checked In' : 'Checked Out'}';
    if (timestamp.isNotEmpty) {
      body += '\n$timestamp';
    }
  } else if (eventType == 'authorized_recognition') {
    final subjectName = data['subject_name']?.toString() ?? 'Unknown';
    final reason = data['reason']?.toString() ?? '';
    
    title = 'Authorized Recognition';
    body = subjectName;
    if (reason.isNotEmpty) {
      body += '\n$reason';
    }
  } else if (eventType == 'unauthorized_detection') {
    final subjectName = data['subject_name']?.toString() ?? 'Unknown';
    final reason = data['reason']?.toString() ?? '';
    
    title = 'Unauthorized Detection';
    body = subjectName;
    if (reason.isNotEmpty) {
      body += '\n$reason';
    }
  } else if (eventType == 'recognized_detection') {
    final subjectName = data['subject_name']?.toString() ?? 'Unknown';
    final reason = data['reason']?.toString() ?? '';
    
    title = 'Recognized Detection';
    body = subjectName;
    if (reason.isNotEmpty) {
      body += '\n$reason';
    }
  } else {
    final subjectName = data['subject_name']?.toString() ?? 'Unknown';
    title = 'Notification';
    body = subjectName;
  }

  const androidDetails = AndroidNotificationDetails(
    'fr_secure_attendance',
    'Attendance Notifications',
    channelDescription: 'Notifications when attendance is marked',
    importance: Importance.high,
    priority: Priority.high,
    showWhen: true,
    enableVibration: true,
    playSound: true,
  );

  const iosDetails = DarwinNotificationDetails(
    presentAlert: true,
    presentBadge: true,
    presentSound: true,
  );

  const notificationDetails = NotificationDetails(
    android: androidDetails,
    iOS: iosDetails,
  );

  // Initialize notifications if not already done
  const androidInitSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
  const iosInitSettings = DarwinInitializationSettings();
  const initSettings = InitializationSettings(
    android: androidInitSettings,
    iOS: iosInitSettings,
  );

  notifications.initialize(initSettings).then((_) {
    notifications.show(
      DateTime.now().millisecondsSinceEpoch % 100000,
      title,
      body,
      notificationDetails,
    );
  });
}

/// iOS background handler
@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  return true;
}

