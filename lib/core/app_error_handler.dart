import 'package:flutter/material.dart';

import '../main.dart';
import '../services/auth_service.dart';
import 'app_exception.dart';

class AppErrorHandler {
  static bool _isHandlingUnauthorized = false;

  static Future<void> handleUnauthorized() async {
    if (_isHandlingUnauthorized) return;
    _isHandlingUnauthorized = true;

    try {
      final authService = AuthService();
      await authService.logout();

      final navigator = navigatorKey.currentState;
      if (navigator != null) {
        navigator.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      }
    } finally {
      _isHandlingUnauthorized = false;
    }
  }

  static AppException normalize(
    Object error, {
    String? context,
  }) {
    return AppException.wrap(error, context: context);
  }
}

