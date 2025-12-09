import 'package:flutter/material.dart';

/// Centralized text styles for the entire app
/// Use these styles consistently across all screens
class AppTextStyles {
  // Screen Titles (Page Headers)
  static TextStyle screenTitle(BuildContext context) {
    return Theme.of(context).textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.bold,
          fontSize: 20,
        ) ?? const TextStyle(fontSize: 20, fontWeight: FontWeight.bold);
  }

  // Card Titles
  static TextStyle cardTitle(BuildContext context) {
    return Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ) ?? const TextStyle(fontSize: 16, fontWeight: FontWeight.bold);
  }

  // Section Headers
  static TextStyle sectionHeader(BuildContext context) {
    return Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ) ?? const TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
  }

  // Body Text - Primary
  static TextStyle bodyLarge(BuildContext context) {
    return Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 15,
        ) ?? const TextStyle(fontSize: 15);
  }

  // Body Text - Secondary
  static TextStyle bodyMedium(BuildContext context) {
    return Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: 14,
        ) ?? const TextStyle(fontSize: 14);
  }

  // Body Text - Small
  static TextStyle bodySmall(BuildContext context) {
    return Theme.of(context).textTheme.bodySmall?.copyWith(
          fontSize: 12,
        ) ?? const TextStyle(fontSize: 12);
  }

  // Labels
  static TextStyle label(BuildContext context) {
    return Theme.of(context).textTheme.bodySmall?.copyWith(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ) ?? TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant);
  }

  // Value Text (for displaying data values)
  static TextStyle value(BuildContext context) {
    return Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ) ?? const TextStyle(fontSize: 14, fontWeight: FontWeight.w500);
  }

  // Stat Value (for statistics/numbers)
  static TextStyle statValue(BuildContext context) {
    return Theme.of(context).textTheme.headlineMedium?.copyWith(
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ) ?? const TextStyle(fontSize: 24, fontWeight: FontWeight.bold);
  }

  // Button Text
  static TextStyle buttonText(BuildContext context) {
    return Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ) ?? const TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
  }

  // Welcome/Header Text
  static TextStyle welcomeText(BuildContext context) {
    return Theme.of(context).textTheme.headlineSmall?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ) ?? const TextStyle(fontSize: 20, fontWeight: FontWeight.bold);
  }

  // Subtitle Text
  static TextStyle subtitle(BuildContext context) {
    return Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontSize: 14,
        ) ?? const TextStyle(fontSize: 14);
  }
}

