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
      ApiConfig.currentSocketBaseUrl,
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
/// STRICT FILTERING: Only shows notifications for logged-in employee matching by FRS ID only
Future<bool> _shouldShowNotificationInIsolate(String eventType, Map<String, dynamic> data) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final userDataJson = prefs.getString('auth_user_data');
    
    // If no user data, filter out ALL notifications (no fallback)
    if (userDataJson == null || userDataJson.isEmpty) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ❌ No user data found - filtering out notification');
      }
      return false;
    }

    Map<String, dynamic> userData;
    try {
      userData = jsonDecode(userDataJson) as Map<String, dynamic>;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ❌ Error parsing user data: $e');
      }
      return false; // Fail closed
    }

    // Get employee FRS ID (REQUIRED for matching)
    var employeeFrsId = userData['employee_frs_id']?.toString() ?? '';
    
    // Note: In isolate, we can't easily fetch employee details via HTTP
    // The main NotificationsService will handle fetching and saving employee_frs_id
    // Once saved, this service will pick it up on next notification
    if (employeeFrsId.isEmpty) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ⚠️ No employee_frs_id found - filtering out notification. Main service will fetch it.');
      }
      return false;
    }

    // Get fields from notification
    final attendeeType = (data['attendee_type']?.toString() ?? '').toLowerCase();
    final subjectFrsId = data['subject_frs_id']?.toString() ?? '';
    
    // STRICT: Only show employee events, filter out ALL others (visitors, labour, etc.)
    if (attendeeType != 'employee') {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ❌ Filtering out non-employee event (attendee_type: $attendeeType)');
      }
      return false;
    }
    
    // STRICT: Match ONLY by FRS ID (no fallbacks, no name matching, no employee ID matching)
    if (subjectFrsId.isNotEmpty && employeeFrsId.isNotEmpty) {
      if (subjectFrsId == employeeFrsId) {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ✅ Employee event matches logged-in employee (FRS ID: $subjectFrsId)');
        }
        return true;
      } else {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ❌ Employee event does not match (subject_frs_id: $subjectFrsId, employee_frs_id: $employeeFrsId)');
        }
        return false;
      }
    }
    
    // If FRS ID is missing from notification, filter it out (no fallback)
    if (kDebugMode) {
      debugPrint('[ForegroundSocketService] ❌ Employee event missing subject_frs_id - filtering out');
    }
    return false;
  } catch (e) {
    if (kDebugMode) {
      debugPrint('[ForegroundSocketService] ❌ Error checking notification filter: $e');
    }
    // On error, filter out (fail closed for security)
    return false;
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

