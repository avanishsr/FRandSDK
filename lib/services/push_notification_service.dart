import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class PushNotificationService {
  static final PushNotificationService _instance = PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  PushNotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  int _notificationId = 0;

  /// Initialize the notification service
  Future<void> initialize() async {
    if (_initialized) return;

    try {
      // Android initialization settings
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      
      // iOS initialization settings
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _notifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      // Request permissions for Android 13+
      if (await _notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>() != null) {
        await _notifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      }

      _initialized = true;
      if (kDebugMode) {
        debugPrint('[PushNotificationService] ✅ Initialized');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PushNotificationService] ❌ Initialization error: $e');
      }
    }
  }

  /// Handle notification tap
  void _onNotificationTapped(NotificationResponse response) {
    if (kDebugMode) {
      debugPrint('[PushNotificationService] Notification tapped: ${response.id}');
    }
    // You can add navigation logic here if needed
  }

  /// Show a push notification with sound
  Future<void> showNotification({
    required String title,
    required String body,
    String? channelId,
    String? channelName,
  }) async {
    if (!_initialized) {
      await initialize();
    }

    try {
      _notificationId++;
      
      // Play beep sound
      await _playBeepSound();

      // Android notification details
      const androidDetails = AndroidNotificationDetails(
        'fr_secure_channel', // channel id
        'FR Secure Notifications', // channel name
        channelDescription: 'Notifications for FR Secure app',
        importance: Importance.high,
        priority: Priority.high,
        showWhen: true,
        enableVibration: true,
        playSound: true,
        // Use default notification sound (system beep)
      );

      // iOS notification details
      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        sound: 'default',
      );

      const notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _notifications.show(
        _notificationId,
        title,
        body,
        notificationDetails,
      );

      if (kDebugMode) {
        debugPrint('[PushNotificationService] 📤 Notification shown: $title');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PushNotificationService] ❌ Error showing notification: $e');
      }
    }
  }

  /// Play beep sound
  /// Note: The beep sound is automatically played by the notification system
  /// when playSound is set to true in the notification details
  Future<void> _playBeepSound() async {
    // The notification sound will play automatically via the notification system
    // This method is kept for potential future custom sound implementation
    if (kDebugMode) {
      debugPrint('[PushNotificationService] 🔊 Notification sound will play automatically');
    }
  }

  /// Cancel all notifications
  Future<void> cancelAll() async {
    await _notifications.cancelAll();
  }

  /// Cancel a specific notification
  Future<void> cancel(int id) async {
    await _notifications.cancel(id);
  }
}

