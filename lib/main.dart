    import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:ui';
import 'app_shell.dart';
import 'services/auth_service.dart';
import 'services/push_notification_service.dart';
import 'services/foreground_socket_service.dart';

// Global navigator key for handling auth redirects
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('[GlobalError] FlutterError: ${details.exception}');
    if (details.stack != null) {
      debugPrint('[GlobalError] Stack: ${details.stack}');
    }
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('[GlobalError] PlatformDispatcher: $error');
    debugPrint('[GlobalError] Stack: $stack');
    return true;
  };
  
  // Initialize services with timeout and error handling to prevent app from hanging
  try {
    // Initialize push notification service with timeout
    await PushNotificationService()
        .initialize()
        .timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            debugPrint('[Main] PushNotificationService initialization timeout');
          },
        )
        .catchError((e) {
      debugPrint('[Main] PushNotificationService initialization error: $e');
    });
  } catch (e) {
    debugPrint('[Main] Error initializing PushNotificationService: $e');
  }

  try {
    // Initialize foreground socket service with timeout
    final foregroundService = ForegroundSocketService();
    await foregroundService
        .initialize()
        .timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            debugPrint('[Main] ForegroundSocketService initialization timeout');
          },
        )
        .catchError((e) {
      debugPrint('[Main] ForegroundSocketService initialization error: $e');
    });

    // Check and restart service if it should be running (e.g., after app was killed)
    // Use timeout to prevent hanging
    await foregroundService
        .ensureServiceRunning()
        .timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            debugPrint('[Main] ForegroundSocketService ensureServiceRunning timeout');
          },
        )
        .catchError((e) {
      debugPrint('[Main] ForegroundSocketService ensureServiceRunning error: $e');
    });
  } catch (e) {
    debugPrint('[Main] Error initializing ForegroundSocketService: $e');
  }
  
  // Always run the app, even if services fail to initialize
  runZonedGuarded(
    () => runApp(const MyApp()),
    (error, stack) {
      debugPrint('[GlobalError] Uncaught zone error: $error');
      debugPrint('[GlobalError] Stack: $stack');
    },
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'FR Secure V5.5',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
        textTheme: const TextTheme(
          // Screen titles
          headlineSmall: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          // Card titles
          titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          // Body text
          bodyLarge: TextStyle(fontSize: 15),
          bodyMedium: TextStyle(fontSize: 14),
          bodySmall: TextStyle(fontSize: 12),
          // Labels
          labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          labelMedium: TextStyle(fontSize: 12),
          labelSmall: TextStyle(fontSize: 11),
          // Stats
          headlineMedium: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
      ),
      home: const LoginPage(),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _identifierController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  // final TextEditingController _otpMobileController = TextEditingController();
  // final TextEditingController _otpController = TextEditingController();
  bool _obscure = true;
  String _selectedRole = 'Employee';
  String _loginMethod = 'Phone';
  bool _credentialLoginLoading = false;
  // bool _otpLoading = false;
  bool _isCheckingAuth = true;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    // _otpMobileController.dispose();
    // _otpController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _checkExistingLogin();
  }

  Future<void> _checkExistingLogin() async {
    try {
      final auth = AuthService();
      // Ensure the correct server (primary/secondary) is restored before any API calls
      await auth.restoreActiveServer();
      // Add timeout to prevent hanging on token retrieval
      final token = await auth
          .getToken()
          .timeout(
            const Duration(seconds: 3),
            onTimeout: () {
              debugPrint('Error checking existing login: getToken() timeout');
              return null;
            },
          );
      
      if (token != null && token.isNotEmpty) {
        // Token exists - navigate to AppShell
        // Token will be validated on first API call
        // If expired, 401 handler will redirect back to login
        if (mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const AppShell()),
          );
          return;
        }
      }
    } catch (e) {
      // If any error occurs, clear invalid token and stay on login page
      debugPrint('Error checking existing login: $e');
      try {
        final auth = AuthService();
        await auth
            .logout()
            .timeout(
              const Duration(seconds: 2),
              onTimeout: () {
                debugPrint('Error checking existing login: logout() timeout');
              },
            )
            .catchError((_) {
          // Ignore logout errors
        });
      } catch (_) {
        // Ignore logout errors
      }
    } finally {
      if (mounted) {
        setState(() => _isCheckingAuth = false);
      }
    }
  }

  Future<void> _attemptLogin() async {
    final auth = AuthService();
    final identifier = _identifierController.text.trim();
    final password = _passwordController.text;

    if (identifier.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Please enter your ${_loginMethod == 'Phone' ? 'mobile' : 'Aadhaar'} number')),
      );
      return;
    }

    if (_loginMethod == 'Phone' && !RegExp(r'^[6-9]\d{9}$').hasMatch(identifier)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid 10-digit mobile number starting with 6-9')),
      );
      return;
    }

    // Aadhaar must be exactly 12 digits (0-9)
    if (_loginMethod == 'Aadhaar' && !RegExp(r'^\d{12}$').hasMatch(identifier)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aadhaar number should be 12 digits')),
      );
      return;
    }

    if (password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your password')),
      );
      return;
    }

    try {
      setState(() => _credentialLoginLoading = true);
      await auth.setSelectedRole(_selectedRole);
      await auth.loginWithCredentials(identifier: identifier, password: password);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const AppShell()),
      );
    } catch (e) {
      if (!mounted) return;
      final rawMessage = e.toString().replaceFirst('Exception: ', '');
      // Show a clearer message when servers are unreachable / network issue
      final bool isNetworkIssue =
          rawMessage.contains('Unable to connect to server');
      final displayMessage = isNetworkIssue
          ? 'Check your internet connection. Server not reachable.'
          : 'Login failed: $rawMessage';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(displayMessage)),
      );
    } finally {
      if (mounted) {
        setState(() => _credentialLoginLoading = false);
      }
    }
  }

  // Future<void> _loginWithOtpFlow() async {
  //   final auth = AuthService();
  //   try {
  //     setState(() => _otpLoading = true);
  //     final mobile = _otpMobileController.text.trim();
  //     if (mobile.isEmpty) throw Exception('Enter mobile number');
  //     await auth.requestOtp(mobile);
  //     if (!mounted) return;
  //     ScaffoldMessenger.of(context).showSnackBar(
  //       const SnackBar(content: Text('OTP sent successfully')),
  //     );
  //   } catch (e) {
  //     if (!mounted) return;
  //     ScaffoldMessenger.of(context).showSnackBar(
  //       SnackBar(content: Text('Failed to request OTP: ${e.toString()}')),
  //     );
  //   } finally {
  //     if (mounted) setState(() => _otpLoading = false);
  //   }
  // }

  // Future<void> _verifyOtpAndLogin() async {
  //   final auth = AuthService();
  //   try {
  //     setState(() => _otpLoading = true);
  //     final mobile = _otpMobileController.text.trim();
  //     final otp = _otpController.text.trim();
  //     if (mobile.isEmpty || otp.isEmpty) throw Exception('Enter mobile and OTP');
  //     await auth.setSelectedRole(_selectedRole);
  //     await auth.verifyOtp(mobileNumber: mobile, otp: otp);
  //     if (!mounted) return;
  //     Navigator.of(context).pushReplacement(
  //       MaterialPageRoute(builder: (_) => const AppShell()),
  //     );
  //   } catch (e) {
  //     if (!mounted) return;
  //     ScaffoldMessenger.of(context).showSnackBar(
  //       SnackBar(content: Text('Login failed: ${e.toString()}')),
  //     );
  //   } finally {
  //     if (mounted) setState(() => _otpLoading = false);
  //   }
  // }

  @override
  Widget build(BuildContext context) {
    // Show loading indicator while checking authentication
    if (_isCheckingAuth) {
      return Scaffold(
        body: Container(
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
          child: const Center(
            child: CircularProgressIndicator(
              color: Colors.white,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: Container(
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
          child: Center(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 40),
                      // Logo/Icon Section
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.shield,
                          size: 64,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Title Section
                      Text(
                        'FR Secure',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 40),
                      // Login Card
                      Card(
                        elevation: 8,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Welcome Back',
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Sign in to continue',
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 24),
                              // Fixed role: Employee (no dropdown / no change)
                              Text(
                                'Role',
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Theme.of(context).colorScheme.outline.withOpacity(0.3),
                                  ),
                                ),
                                child: Row(
                                  children: const [
                                    Icon(Icons.person_outline, size: 20),
                                    SizedBox(width: 8),
                                    Text('Employee'),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              // Login Options
                              Text(
                                'Login with',
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              ToggleButtons(
                                isSelected: [
                                  _loginMethod == 'Phone',
                                  _loginMethod == 'Aadhaar',
                                ],
                                borderRadius: BorderRadius.circular(12),
                                onPressed: (index) {
                                  setState(() => _loginMethod = index == 0 ? 'Phone' : 'Aadhaar');
                                },
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.phone_outlined, size: 18),
                                        const SizedBox(width: 8),
                                        Text('Mobile'),
                                      ],
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.fingerprint_outlined, size: 18),
                                        const SizedBox(width: 8),
                                        Text('Aadhaar'),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _loginMethod == 'Phone' ? 'Mobile Number' : 'Aadhaar Number',
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: _identifierController,
                                keyboardType: _loginMethod == 'Phone' ? TextInputType.phone : TextInputType.number,
                                maxLength: _loginMethod == 'Phone' ? 10 : 12,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(_loginMethod == 'Phone' ? 10 : 12),
                                ],
                                decoration: InputDecoration(
                                  hintText: _loginMethod == 'Phone'
                                      ? 'Enter your mobile number'
                                      : 'Enter your Aadhaar number',
                                  prefixIcon: Icon(_loginMethod == 'Phone' ? Icons.phone_outlined : Icons.fingerprint_outlined),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  counterText: '',
                                  filled: true,
                                  fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
                                ),
                              ),
                              const SizedBox(height: 16),
                              // Password Field
                              Text(
                                'Password',
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: _passwordController,
                                obscureText: _obscure,
                                decoration: InputDecoration(
                                  hintText: 'Enter your password',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                    onPressed: () => setState(() => _obscure = !_obscure),
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  filled: true,
                                  fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
                                ),
                              ),
                              const SizedBox(height: 24),
                              // Login Button
                              SizedBox(
                                height: 52,
                                child: FilledButton.icon(
                                  onPressed: _credentialLoginLoading ? null : _attemptLogin,
                                  icon: _credentialLoginLoading
                                      ? const SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.login),
                                  label: Text(
                                    _credentialLoginLoading ? 'Logging in...' : 'Login',
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                  ),
                                  style: FilledButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              // Divider
                              // Row(
                              //   children: [
                              //     Expanded(child: Divider(color: Theme.of(context).colorScheme.outline.withOpacity(0.3))),
                              //     Padding(
                              //       padding: const EdgeInsets.symmetric(horizontal: 16),
                              //       child: Text(
                              //         'OR',
                              //         style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              //               color: Theme.of(context).colorScheme.onSurfaceVariant,
                              //             ),
                              //       ),
                              //     ),
                              //     Expanded(child: Divider(color: Theme.of(context).colorScheme.outline.withOpacity(0.3))),
                              //   ],
                              // ),
                              // const SizedBox(height: 16),
                              // // OTP Login Button
                              // OutlinedButton.icon(
                              //   onPressed: () {
                              //     showModalBottomSheet(
                              //       context: context,
                              //       isScrollControlled: true,
                              //       backgroundColor: Colors.transparent,
                              //       builder: (ctx) {
                              //         return Container(
                              //           decoration: BoxDecoration(
                              //             color: Theme.of(context).colorScheme.surface,
                              //             borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                              //           ),
                              //           child: Padding(
                              //             padding: EdgeInsets.only(
                              //               bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
                              //               left: 24,
                              //               right: 24,
                              //               top: 24,
                              //             ),
                              //             child: Column(
                              //               mainAxisSize: MainAxisSize.min,
                              //               crossAxisAlignment: CrossAxisAlignment.stretch,
                              //               children: [
                              //                 Row(
                              //                   children: [
                              //                     Expanded(
                              //                       child: Text(
                              //                         'Login with OTP',
                              //                         style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              //                               fontWeight: FontWeight.bold,
                              //                             ),
                              //                       ),
                              //                     ),
                              //                     IconButton(
                              //                       icon: const Icon(Icons.close),
                              //                       onPressed: () => Navigator.of(ctx).pop(),
                              //                     ),
                              //                   ],
                              //                 ),
                              //                 const SizedBox(height: 24),
                              //                 TextField(
                              //                   controller: _otpMobileController,
                              //                   keyboardType: TextInputType.phone,
                              //                   decoration: InputDecoration(
                              //                     hintText: 'Enter mobile number',
                              //                     prefixIcon: const Icon(Icons.phone_outlined),
                              //                     border: OutlineInputBorder(
                              //                       borderRadius: BorderRadius.circular(12),
                              //                     ),
                              //                     filled: true,
                              //                     fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
                              //                   ),
                              //                 ),
                              //                 const SizedBox(height: 16),
                              //                 Row(
                              //                   children: [
                              //                     Expanded(
                              //                       child: TextField(
                              //                         controller: _otpController,
                              //                         keyboardType: TextInputType.number,
                              //                         decoration: InputDecoration(
                              //                           hintText: 'Enter OTP',
                              //                           prefixIcon: const Icon(Icons.pin_outlined),
                              //                           border: OutlineInputBorder(
                              //                             borderRadius: BorderRadius.circular(12),
                              //                           ),
                              //                           filled: true,
                              //                           fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
                              //                         ),
                              //                       ),
                              //                     ),
                              //                     const SizedBox(width: 12),
                              //                     SizedBox(
                              //                       height: 56,
                              //                       width: 120,
                              //                       child: ElevatedButton(
                              //                         onPressed: _otpLoading ? null : _loginWithOtpFlow,
                              //                         style: ElevatedButton.styleFrom(
                              //                           shape: RoundedRectangleBorder(
                              //                             borderRadius: BorderRadius.circular(12),
                              //                           ),
                              //                         ),
                              //                         child: _otpLoading
                              //                             ? const SizedBox(
                              //                                 height: 20,
                              //                                 width: 20,
                              //                                 child: CircularProgressIndicator(strokeWidth: 2),
                              //                               )
                              //                             : const Text('Send OTP'),
                              //                       ),
                              //                     ),
                              //                   ],
                              //                 ),
                              //                 const SizedBox(height: 16),
                              //                 SizedBox(
                              //                   height: 52,
                              //                   child: FilledButton.icon(
                              //                     onPressed: _otpLoading ? null : _verifyOtpAndLogin,
                              //                     icon: _otpLoading
                              //                         ? const SizedBox(
                              //                             height: 20,
                              //                             width: 20,
                              //                             child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              //                           )
                              //                         : const Icon(Icons.verified_user),
                              //                     label: const Text('Verify & Login'),
                              //                     style: FilledButton.styleFrom(
                              //                       shape: RoundedRectangleBorder(
                              //                         borderRadius: BorderRadius.circular(12),
                              //                       ),
                              //                     ),
                              //                   ),
                              //                 ),
                              //               ],
                              //             ),
                              //           ),
                              //         );
                              //       },
                              //     );
                              //   },
                              //   icon: const Icon(Icons.sms_outlined),
                              //   label: const Text('Login with OTP'),
                              //   style: OutlinedButton.styleFrom(
                              //     padding: const EdgeInsets.symmetric(vertical: 16),
                              //     shape: RoundedRectangleBorder(
                              //       borderRadius: BorderRadius.circular(12),
                              //     ),
                              //   ),
                              // ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// screens moved to dedicated files under lib/screens and shell in app_shell.dart
