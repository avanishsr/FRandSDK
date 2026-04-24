import 'dart:io';
import 'dart:convert';

enum AppErrorType {
  network,
  unauthorized,
  server,
  parsing,
  validation,
  unknown,
}

class AppException implements Exception {
  final AppErrorType type;
  final String message;
  final int? statusCode;
  final Object? cause;

  const AppException({
    required this.type,
    required this.message,
    this.statusCode,
    this.cause,
  });

  factory AppException.unauthorized([String message = 'Session expired. Please login again.']) {
    return AppException(type: AppErrorType.unauthorized, message: message, statusCode: 401);
  }

  factory AppException.fromHttp({
    required int statusCode,
    required dynamic responseBody,
    required String fallbackMessage,
  }) {
    if (statusCode == 401) {
      return AppException.unauthorized();
    }

    String parsedMessage = fallbackMessage;
    try {
      if (responseBody is String && responseBody.isNotEmpty) {
        final decoded = jsonDecode(responseBody);
        if (decoded is Map) {
          parsedMessage = decoded['message']?.toString() ??
              decoded['error']?.toString() ??
              fallbackMessage;
        }
      } else if (responseBody is Map) {
        parsedMessage = responseBody['message']?.toString() ??
            responseBody['error']?.toString() ??
            fallbackMessage;
      }
    } catch (_) {
      // Keep fallback message.
    }

    final type = statusCode >= 500 ? AppErrorType.server : AppErrorType.validation;
    return AppException(
      type: type,
      message: parsedMessage,
      statusCode: statusCode,
    );
  }

  factory AppException.wrap(
    Object error, {
    String? context,
  }) {
    if (error is AppException) return error;

    final prefix = (context == null || context.isEmpty) ? '' : '$context: ';
    final rawMessage = error.toString().replaceFirst('Exception: ', '');

    if (error is SocketException || rawMessage.toLowerCase().contains('socketexception')) {
      return AppException(
        type: AppErrorType.network,
        message: '${prefix}Unable to connect to server. Please check your internet connection.',
        cause: error,
      );
    }

    if (error is FormatException || rawMessage.toLowerCase().contains('invalid json')) {
      return AppException(
        type: AppErrorType.parsing,
        message: '${prefix}Received an invalid server response.',
        cause: error,
      );
    }

    return AppException(
      type: AppErrorType.unknown,
      message: '$prefix$rawMessage',
      cause: error,
    );
  }

  @override
  String toString() => message;
}

