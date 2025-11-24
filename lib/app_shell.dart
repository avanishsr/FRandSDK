import 'package:flutter/material.dart';
import 'screens/home_tab.dart';
import 'screens/attendance_tab.dart';
import 'screens/profile_tab.dart';
import 'screens/vehicle_tab.dart';
import 'screens/visitors_tab.dart';
import 'services/auth_service.dart';
import 'services/notifications_service.dart';
import 'main.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _currentIndex = 0;
  final GlobalKey _attendanceTabKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('CLMS Mobile'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => _showNotifications(context),
            tooltip: 'Notifications',
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              if (value == 'logout') {
                _handleLogout(context);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Logout', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          const HomeTab(),
          AttendanceTab(key: _attendanceTabKey),
          const ProfileTab(),
          const VehicleTab(),
          const VisitorsTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) {
          final previousIndex = _currentIndex;
          setState(() => _currentIndex = i);
          // Refresh attendance tab when switching to it
          if (i == 1 && previousIndex != 1) {
            final state = _attendanceTabKey.currentState;
            if (state != null) {
              (state as AttendanceTabState).refreshAttendance();
            }
          }
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), label: 'Attendance'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
          NavigationDestination(icon: Icon(Icons.directions_car_outlined), label: 'Vehicle'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Visitors'),
        ],
      ),
    );
  }

  Future<void> _showNotifications(BuildContext context) async {
    final notificationsService = NotificationsService();
    List<Map<String, dynamic>> notifications = [];
    bool isLoading = true;

    try {
      notifications = await notificationsService.getNotificationsList();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading notifications: ${e.toString()}')),
        );
      }
    } finally {
      isLoading = false;
    }

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, controller) => Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Notifications',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : notifications.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.notifications_none, size: 64, color: Colors.grey),
                                const SizedBox(height: 16),
                                Text(
                                  'No notifications',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ],
                            ),
                          )
                        : ListView(
                            controller: controller,
                            children: notifications.asMap().entries.map((entry) {
                              final notification = entry.value;
                              final title = notification['title'] ??
                                  notification['message'] ??
                                  notification['action'] ??
                                  'Notification';
                              final body = notification['body'] ??
                                  notification['description'] ??
                                  notification['details'] ??
                                  'No description';
                              final timestamp = notification['timestamp'] ??
                                  notification['created_at'] ??
                                  notification['date'];

                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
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
                                  isThreeLine: true,
                                ),
                              );
                            }).toList(),
                          ),
              ),
            ],
          ),
        ),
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

  Future<void> _handleLogout(BuildContext context) async {
    // Show confirmation dialog
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (shouldLogout == true && context.mounted) {
      try {
        final authService = AuthService();
        await authService.logout();
        
        if (!context.mounted) return;
        
        // Navigate to login page and clear navigation stack
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error during logout: ${e.toString()}')),
        );
      }
    }
  }
}


