import 'dart:async';
import 'package:flutter/material.dart';
import '../config/api_config.dart';
import '../services/notifications_service.dart';
import 'home_tab.dart';

class NotificationsTab extends StatefulWidget {
  final VoidCallback? onClose;
  final ValueChanged<int>? onNotificationCountChanged;
  
  const NotificationsTab({super.key, this.onClose, this.onNotificationCountChanged});

  @override
  State<NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends State<NotificationsTab> {
  final NotificationsService _notificationsService = NotificationsService();
  final List<Map<String, dynamic>> _notifications = [];
  bool _isLoading = true;
  bool _isConnected = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initializeNotifications();
  }

  Future<void> _initializeNotifications() async {
    // Add listener for notifications
    _notificationsService.addListener(_handleNotification);
    
    // Connect to Socket.IO server
    await _connectToSocket();
    
    // Notify parent of initial count
    if (mounted) {
      widget.onNotificationCountChanged?.call(_notifications.length);
    }
  }

  Future<void> _connectToSocket() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await _notificationsService.connect(ApiConfig.currentSocketBaseUrl);
      
      // Listen for connection status changes
      _notificationsService.addListener((data) {
        if (data['type'] == 'connection') {
          if (mounted) {
            setState(() {
              _isConnected = data['status'] == 'connected';
              if (data['status'] == 'connected') {
                _isLoading = false;
                _errorMessage = null;
              }
            });
          }
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isConnected = false;
          _errorMessage = 'Failed to connect: ${e.toString()}';
        });
      }
    }
  }

  void _handleNotification(Map<String, dynamic> notification) {
    if (notification['type'] == 'connection') {
      // Handle connection status updates
      if (mounted) {
        setState(() {
          _isConnected = notification['status'] == 'connected';
        });
      }
      return;
    }

    // Handle actual notifications
    if (mounted) {
      setState(() {
        _isLoading = false;
        // Add notification to the top of the list
        _notifications.insert(0, notification);
        // Keep only the latest 100 notifications
        if (_notifications.length > 100) {
          _notifications.removeRange(100, _notifications.length);
        }
        // Notify parent of count change
        widget.onNotificationCountChanged?.call(_notifications.length);
      });
    }
  }

  @override
  void dispose() {
    _notificationsService.removeListener(_handleNotification);
    _notificationsService.dispose();
    super.dispose();
  }

  Color _getNotificationColor(String type) {
    switch (type) {
      case 'authorized':
        return Colors.green;
      case 'unauthorized':
        return Colors.red;
      case 'recognized':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  IconData _getNotificationIcon(String type) {
    switch (type) {
      case 'authorized':
        return Icons.check_circle;
      case 'unauthorized':
        return Icons.warning;
      case 'recognized':
        return Icons.person;
      default:
        return Icons.notifications;
    }
  }

  String _formatTimestamp(String timestampStr) {
    try {
      final timestamp = DateTime.parse(timestampStr);
      final now = DateTime.now();
      final difference = now.difference(timestamp);

      if (difference.inDays == 0) {
        if (difference.inHours == 0) {
          if (difference.inMinutes == 0) {
            return 'Just now';
          }
          return '${difference.inMinutes} minute${difference.inMinutes == 1 ? '' : 's'} ago';
        }
        return '${difference.inHours} hour${difference.inHours == 1 ? '' : 's'} ago';
      } else if (difference.inDays == 1) {
        return 'Yesterday';
      } else if (difference.inDays < 7) {
        return '${difference.inDays} day${difference.inDays == 1 ? '' : 's'} ago';
      } else {
        return '${timestamp.day}/${timestamp.month}/${timestamp.year}';
      }
    } catch (e) {
      return timestampStr;
    }
  }

  String _formatDateTime(String timestampStr) {
    try {
      final timestamp = DateTime.parse(timestampStr);
      // Format: "DD/MM/YYYY HH:MM"
      final day = timestamp.day.toString().padLeft(2, '0');
      final month = timestamp.month.toString().padLeft(2, '0');
      final year = timestamp.year;
      final hour = timestamp.hour.toString().padLeft(2, '0');
      final minute = timestamp.minute.toString().padLeft(2, '0');
      return '$day/$month/$year $hour:$minute';
    } catch (e) {
      return timestampStr;
    }
  }

  void _dismissNotification(int index) {
    if (mounted) {
      setState(() {
        _notifications.removeAt(index);
        // Notify parent of count change
        widget.onNotificationCountChanged?.call(_notifications.length);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _notifications.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null && _notifications.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _connectToSocket,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry Connection'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _connectToSocket,
      child: ListView(
        children: [
          // Header with Gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.primaryContainer,
                ],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.notifications,
                        size: 32,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Notifications',
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: _isConnected ? Colors.green : Colors.red,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _isConnected ? 'Live updates active' : 'Disconnected',
                                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      color: Colors.white70,
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Close button
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: widget.onClose ?? () {
                        // Default: try to find AppShell and go back to home
                        // This is a fallback if onClose is not provided
                        Navigator.of(context).pop();
                      },
                      tooltip: 'Close',
                    ),
                    if (!_isConnected)
                      IconButton(
                        icon: const Icon(Icons.refresh, color: Colors.white),
                        onPressed: _connectToSocket,
                        tooltip: 'Reconnect',
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Notifications List
          if (_notifications.isEmpty)
            HomeCard(
              title: 'Notifications',
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.notifications_none,
                      size: 64,
                      color: Colors.grey.withOpacity(0.5),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _isConnected 
                          ? 'No notifications yet' 
                          : 'Waiting for connection...',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: Colors.grey,
                          ),
                    ),
                  ],
                ),
              ),
            )
          else
            ..._notifications.asMap().entries.map((entry) {
              final index = entry.key;
              final notification = entry.value;
              final type = notification['type']?.toString() ?? 'unknown';
              final color = _getNotificationColor(type);
              final icon = _getNotificationIcon(type);
              final timestampStr = notification['timestamp']?.toString() ?? '';

              return HomeCard(
                title: notification['title']?.toString() ?? 'Notification',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Notification content
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: color.withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              icon,
                              color: color,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  notification['body']?.toString() ?? 'No description',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 4),
                                // Date and Time
                                Text(
                                  _formatDateTime(timestampStr),
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w500,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                // Relative time
                                Text(
                                  _formatTimestamp(timestampStr),
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.7),
                                      ),
                                ),
                              ],
                            ),
                          ),
                          // Close/Dismiss button
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            color: Colors.grey,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => _dismissNotification(index),
                            tooltip: 'Dismiss',
                          ),
                        ],
                      ),
                    ),

                    // Additional details if available
                    if (notification['camera_name'] != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            const Icon(Icons.videocam, size: 16, color: Colors.grey),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Camera: ${notification['camera_name']}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),

                    if (notification['subject_group'] != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            const Icon(Icons.group, size: 16, color: Colors.grey),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Group: ${notification['subject_group']}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            }).toList(),
        ],
      ),
    );
  }
}
