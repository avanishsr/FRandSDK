import 'package:flutter/material.dart';
import 'home_tab.dart';
import '../services/notifications_service.dart';

class NotificationsTab extends StatefulWidget {
  const NotificationsTab({super.key});

  @override
  State<NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends State<NotificationsTab> {
  final NotificationsService _notificationsService = NotificationsService();
  List<Map<String, dynamic>> _notifications = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final notifications = await _notificationsService.getNotificationsList();
      setState(() {
        _notifications = notifications;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error loading notifications: ${e.toString()}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_errorMessage!),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadNotifications,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_notifications.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.notifications_none, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('No notifications'),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _loadNotifications,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadNotifications,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // Summary Card
          HomeCard(
            title: 'Notifications',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _StatItem(
                  label: 'Total',
                  value: '${_notifications.length}',
                  icon: Icons.notifications,
                  color: Colors.blue,
                ),
                _StatItem(
                  label: 'Unread',
                  value: '${_notifications.length}',
                  icon: Icons.mark_email_unread,
                  color: Colors.orange,
                ),
              ],
            ),
          ),

          // Notifications List
          ..._notifications.asMap().entries.map((entry) {
            final index = entry.key;
            final notification = entry.value;
            
            final title = notification['title'] ?? 
                         notification['message'] ?? 
                         notification['action'] ?? 
                         'Notification ${index + 1}';
            final body = notification['body'] ?? 
                        notification['description'] ?? 
                        notification['details'] ?? 
                        'No description';
            final timestamp = notification['timestamp'] ?? 
                            notification['created_at'] ?? 
                            notification['date'];

            return Card(
              margin: const EdgeInsets.symmetric(vertical: 6),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: _getNotificationColor(notification).withOpacity(0.2),
                  child: Icon(
                    _getNotificationIcon(notification),
                    color: _getNotificationColor(notification),
                  ),
                ),
                title: Text(
                  title.toString(),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text(body.toString()),
                    if (timestamp != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _formatTimestamp(timestamp),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ],
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    // TODO: Mark as read or dismiss
                  },
                ),
                isThreeLine: true,
              ),
            );
          }).toList(),
        ],
      ),
    );
  }

  IconData _getNotificationIcon(Map<String, dynamic> notification) {
    final type = (notification['type'] ?? notification['category'] ?? '').toString().toLowerCase();
    if (type.contains('attendance')) return Icons.calendar_today;
    if (type.contains('vehicle')) return Icons.directions_car;
    if (type.contains('system')) return Icons.settings;
    if (type.contains('error')) return Icons.error;
    return Icons.notifications;
  }

  Color _getNotificationColor(Map<String, dynamic> notification) {
    final type = (notification['type'] ?? notification['category'] ?? '').toString().toLowerCase();
    if (type.contains('attendance')) return Colors.green;
    if (type.contains('vehicle')) return Colors.blue;
    if (type.contains('system')) return Colors.orange;
    if (type.contains('error')) return Colors.red;
    return Colors.grey;
  }

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return '';
    try {
      final date = DateTime.parse(timestamp.toString());
      final now = DateTime.now();
      final difference = now.difference(date);

      if (difference.inDays == 0) {
        if (difference.inHours == 0) {
          return '${difference.inMinutes} minutes ago';
        }
        return '${difference.inHours} hours ago';
      } else if (difference.inDays == 1) {
        return 'Yesterday';
      } else if (difference.inDays < 7) {
        return '${difference.inDays} days ago';
      } else {
        return '${date.day}/${date.month}/${date.year}';
      }
    } catch (e) {
      return timestamp.toString();
    }
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color, size: 32),
        const SizedBox(height: 8),
        Text(
          value,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
