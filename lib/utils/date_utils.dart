import 'package:intl/intl.dart';

/// Utility class for date and time operations
/// Handles UTC to IST conversion for display
class DateUtils {
  // IST is UTC+5:30
  static const Duration istOffset = Duration(hours: 5, minutes: 30);

  /// Convert UTC DateTime to IST DateTime
  static DateTime utcToIst(DateTime utcDateTime) {
    return utcDateTime.add(istOffset);
  }

  /// Parse a UTC date string and convert to IST
  static DateTime? parseUtcToIst(String? dateString) {
    if (dateString == null || dateString.isEmpty) return null;
    try {
      final utcDate = DateTime.parse(dateString);
      // If the date string doesn't have timezone info, assume it's UTC
      final utcDateTime = utcDate.isUtc ? utcDate : DateTime.utc(
        utcDate.year,
        utcDate.month,
        utcDate.day,
        utcDate.hour,
        utcDate.minute,
        utcDate.second,
        utcDate.millisecond,
      );
      return utcToIst(utcDateTime);
    } catch (e) {
      return null;
    }
  }

  /// Format time in IST (from UTC stored value)
  static String formatTimeInIst(dynamic timeValue) {
    if (timeValue == null) return 'N/A';
    try {
      final utcDate = DateTime.parse(timeValue.toString());
      final istDate = utcDate.isUtc ? utcToIst(utcDate) : utcDate;
      return DateFormat('hh:mm a').format(istDate);
    } catch (e) {
      return timeValue.toString();
    }
  }

  /// Format date in IST (from UTC stored value)
  static String formatDateInIst(dynamic dateValue) {
    if (dateValue == null) return 'N/A';
    try {
      final utcDate = DateTime.parse(dateValue.toString());
      final istDate = utcDate.isUtc ? utcToIst(utcDate) : utcDate;
      return DateFormat('dd MMM yyyy').format(istDate);
    } catch (e) {
      return dateValue.toString();
    }
  }

  /// Format date and time in IST (from UTC stored value)
  static String formatDateTimeInIst(dynamic dateTimeValue) {
    if (dateTimeValue == null) return 'N/A';
    try {
      final utcDate = DateTime.parse(dateTimeValue.toString());
      final istDate = utcDate.isUtc ? utcToIst(utcDate) : utcDate;
      return DateFormat('dd MMM yyyy, hh:mm a').format(istDate);
    } catch (e) {
      return dateTimeValue.toString();
    }
  }

  /// Parse attendance date field (handles various formats)
  static DateTime? parseAttendanceDate(dynamic dateValue, {DateTime? fallbackFromInTime}) {
    if (dateValue == null) {
      // Try to extract from in_time if date is missing
      if (fallbackFromInTime != null) {
        return fallbackFromInTime;
      }
      return null;
    }

    try {
      if (dateValue is String) {
        final parsed = DateTime.parse(dateValue);
        return parsed.isUtc ? utcToIst(parsed) : parsed;
      } else if (dateValue is DateTime) {
        return dateValue.isUtc ? utcToIst(dateValue) : dateValue;
      } else {
        // Try parsing as string
        final parsed = DateTime.parse(dateValue.toString());
        return parsed.isUtc ? utcToIst(parsed) : parsed;
      }
    } catch (e) {
      // Try parsing as date-only format (YYYY-MM-DD)
      try {
        final dateStr = dateValue.toString().split(' ')[0];
        final parts = dateStr.split('-');
        if (parts.length == 3) {
          return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
        }
      } catch (e2) {
        // Return null if all parsing fails
      }
      return null;
    }
  }

  /// Get date key for grouping (normalized to start of day in IST)
  static DateTime getDateKey(DateTime date) {
    final istDate = date.isUtc ? utcToIst(date) : date;
    return DateTime(istDate.year, istDate.month, istDate.day);
  }

  /// Format date range for API calls
  static String formatDateRange(DateTime start, DateTime end) {
    return '${DateFormat('yyyy-MM-dd').format(start)} to ${DateFormat('yyyy-MM-dd').format(end)}';
  }

  /// Format month string (YYYY-MM)
  static String formatMonth(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}';
  }

  /// Get start and end of month
  static Map<String, DateTime> getMonthRange(DateTime date) {
    final start = DateTime(date.year, date.month, 1);
    final end = DateTime(date.year, date.month + 1, 0);
    return {'start': start, 'end': end};
  }

  /// Calculate duration between two times in hours
  static double calculateHours(DateTime start, DateTime end) {
    final duration = end.difference(start);
    return duration.inMinutes / 60.0;
  }

  /// Format duration as hours string
  static String formatHours(double hours) {
    return '${hours.toStringAsFixed(1)}h';
  }
}

