import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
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
    if (_isServiceRunning) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] Service already running');
      }
      return;
    }

    try {
      final service = FlutterBackgroundService();
      final isRunning = await service.isRunning();
      
      if (!isRunning) {
        await service.startService();
        _isServiceRunning = true;
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ✅ Service started');
        }
      } else {
        _isServiceRunning = true;
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] Service was already running');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ForegroundSocketService] ❌ Failed to start service: $e');
      }
      _isServiceRunning = false;
    }
  }

  /// Stop the foreground service
  Future<void> stopService() async {
    if (!_isServiceRunning) {
      return;
    }

    try {
      final service = FlutterBackgroundService();
      final isRunning = await service.isRunning();
      
      if (isRunning) {
        service.invoke("stop");
        _isServiceRunning = false;
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] ✅ Service stopped');
        }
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
      ..on('attendance_marked', (data) {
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

          // Show notification
          _showAttendanceNotificationInIsolate(notificationData);
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[ForegroundSocketService] Error handling attendance_marked: $e');
          }
        }
      })
      // Also listen for other events
      ..on('authorized_recognition', (data) {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] 📨 Received authorized_recognition');
        }
      })
      ..on('unauthorized_detection', (data) {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] 📨 Received unauthorized_detection');
        }
      })
      ..on('recognized_detection', (data) {
        if (kDebugMode) {
          debugPrint('[ForegroundSocketService] 📨 Received recognized_detection');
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

/// Show attendance notification from isolate
void _showAttendanceNotificationInIsolate(Map<String, dynamic> data) {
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

