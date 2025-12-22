import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'screens/home_tab.dart';
import 'screens/attendance_tab.dart';
import 'screens/profile_tab.dart';
import 'screens/vehicle_tab.dart';
import 'screens/visitors_tab.dart';
import 'screens/notifications_tab.dart';
import 'services/auth_service.dart';
import 'services/foreground_socket_service.dart';
import 'main.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _currentIndex = 0;
  final GlobalKey _attendanceTabKey = GlobalKey();
  int _notificationCount = 0;

  @override
  void initState() {
    super.initState();
    // Observe app lifecycle changes
    WidgetsBinding.instance.addObserver(this);
    // Start foreground service when app shell is created (after login)
    _startForegroundService();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    final foregroundService = ForegroundSocketService();
    
    if (state == AppLifecycleState.resumed) {
      // App came to foreground - ensure service is running
      foregroundService.ensureServiceRunning();
    }
  }

  Future<void> _startForegroundService() async {
    try {
      final foregroundService = ForegroundSocketService();
      await foregroundService.startService();
    } catch (e) {
      debugPrint('Error starting foreground service: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('FR Secure'),
        automaticallyImplyLeading: _currentIndex == 5,
        leading: _currentIndex == 5
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  setState(() {
                    _currentIndex = 0; // Go back to home
                  });
                },
              )
            : null,
        actions: [
          // Notification button (only show when not on notifications page)
          if (_currentIndex != 5)
            Stack(
              children: [
                IconButton(
                  icon: const Icon(Icons.notifications_outlined),
                  onPressed: () {
                    setState(() {
                      _currentIndex = 5; // Switch to notifications tab
                    });
                  },
                  tooltip: 'Notifications',
                ),
                if (_notificationCount > 0)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      child: Text(
                        _notificationCount > 99 ? '99+' : '$_notificationCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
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
          NotificationsTab(
            onClose: () {
              setState(() {
                _currentIndex = 0; // Go back to home
              });
            },
            onNotificationCountChanged: (count) {
              setState(() {
                _notificationCount = count;
              });
            },
          ), // Notifications tab is accessed via AppBar button, not bottom nav
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex.clamp(0, 4), // Ensure index is always in valid range (0-4)
        onDestinationSelected: (i) {
          final previousIndex = _currentIndex;
          // Don't allow navigation to index 5 (notifications) from bottom nav
          if (i >= 5) return;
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
        
        // Stop foreground service on logout
        try {
          final foregroundService = ForegroundSocketService();
          await foregroundService.stopService();
        } catch (e) {
          debugPrint('Error stopping foreground service: $e');
        }
        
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


