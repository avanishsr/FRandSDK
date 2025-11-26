  import 'package:flutter/material.dart';
import 'app_shell.dart';
import 'services/auth_service.dart';

// Global navigator key for handling auth redirects
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'FR Secure',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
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
  final TextEditingController _otpMobileController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();
  bool _obscure = true;
  String _selectedRole = 'Employee';
  String _loginMethod = 'Phone';
  bool _credentialLoginLoading = false;
  bool _otpLoading = false;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    _otpMobileController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _checkExistingLogin();
  }

  Future<void> _checkExistingLogin() async {
    // Don't auto-login - always show login page
    // If token exists but is expired, 401 errors will redirect to login
    // This ensures user always sees login screen and can re-authenticate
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

    if (_loginMethod == 'Aadhaar' && identifier.length != 12) {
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
      final message = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Login failed: $message')),
      );
    } finally {
      if (mounted) {
        setState(() => _credentialLoginLoading = false);
      }
    }
  }

  Future<void> _loginWithOtpFlow() async {
    final auth = AuthService();
    try {
      setState(() => _otpLoading = true);
      final mobile = _otpMobileController.text.trim();
      if (mobile.isEmpty) throw Exception('Enter mobile number');
      await auth.requestOtp(mobile);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('OTP sent successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to request OTP: ${e.toString()}')),
      );
    } finally {
      if (mounted) setState(() => _otpLoading = false);
    }
  }

  Future<void> _verifyOtpAndLogin() async {
    final auth = AuthService();
    try {
      setState(() => _otpLoading = true);
      final mobile = _otpMobileController.text.trim();
      final otp = _otpController.text.trim();
      if (mobile.isEmpty || otp.isEmpty) throw Exception('Enter mobile and OTP');
      await auth.setSelectedRole(_selectedRole);
      await auth.verifyOtp(mobileNumber: mobile, otp: otp);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const AppShell()),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Login failed: ${e.toString()}')),
      );
    } finally {
      if (mounted) setState(() => _otpLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                              // Role Selection
                              Text(
                                'I am a',
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                value: _selectedRole,
                                items: const [
                                  DropdownMenuItem(
                                    value: 'Employee',
                                    child: Row(
                                      children: [
                                        Icon(Icons.person_outline, size: 20),
                                        SizedBox(width: 8),
                                        Text('Employee'),
                                      ],
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Contractor',
                                    child: Row(
                                      children: [
                                        Icon(Icons.business_outlined, size: 20),
                                        SizedBox(width: 8),
                                        Text('Contractor'),
                                      ],
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Contract Labour',
                                    child: Row(
                                      children: [
                                        Icon(Icons.work_outline, size: 20),
                                        SizedBox(width: 8),
                                        Text('Contract Labour'),
                                      ],
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Visitor',
                                    child: Row(
                                      children: [
                                        Icon(Icons.person_pin_outlined, size: 20),
                                        SizedBox(width: 8),
                                        Text('Visitor'),
                                      ],
                                    ),
                                  ),
                                ],
                                onChanged: (v) => setState(() => _selectedRole = v ?? 'Employee'),
                                decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.work_outline),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  filled: true,
                                  fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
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
                                decoration: InputDecoration(
                                  hintText: _loginMethod == 'Phone'
                                      ? 'Enter your mobile number'
                                      : 'Enter your Aadhaar number',
                                  prefixIcon: Icon(_loginMethod == 'Phone' ? Icons.phone_outlined : Icons.fingerprint_outlined),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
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
                              Row(
                                children: [
                                  Expanded(child: Divider(color: Theme.of(context).colorScheme.outline.withOpacity(0.3))),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16),
                                    child: Text(
                                      'OR',
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  Expanded(child: Divider(color: Theme.of(context).colorScheme.outline.withOpacity(0.3))),
                                ],
                              ),
                              const SizedBox(height: 16),
                              // OTP Login Button
                              OutlinedButton.icon(
                                onPressed: () {
                                  showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    backgroundColor: Colors.transparent,
                                    builder: (ctx) {
                                      return Container(
                                        decoration: BoxDecoration(
                                          color: Theme.of(context).colorScheme.surface,
                                          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                                        ),
                                        child: Padding(
                                          padding: EdgeInsets.only(
                                            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
                                            left: 24,
                                            right: 24,
                                            top: 24,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment: CrossAxisAlignment.stretch,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      'Login with OTP',
                                                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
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
                                              const SizedBox(height: 24),
                                              TextField(
                                                controller: _otpMobileController,
                                                keyboardType: TextInputType.phone,
                                                decoration: InputDecoration(
                                                  hintText: 'Enter mobile number',
                                                  prefixIcon: const Icon(Icons.phone_outlined),
                                                  border: OutlineInputBorder(
                                                    borderRadius: BorderRadius.circular(12),
                                                  ),
                                                  filled: true,
                                                  fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: TextField(
                                                      controller: _otpController,
                                                      keyboardType: TextInputType.number,
                                                      decoration: InputDecoration(
                                                        hintText: 'Enter OTP',
                                                        prefixIcon: const Icon(Icons.pin_outlined),
                                                        border: OutlineInputBorder(
                                                          borderRadius: BorderRadius.circular(12),
                                                        ),
                                                        filled: true,
                                                        fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  SizedBox(
                                                    height: 56,
                                                    width: 120,
                                                    child: ElevatedButton(
                                                      onPressed: _otpLoading ? null : _loginWithOtpFlow,
                                                      style: ElevatedButton.styleFrom(
                                                        shape: RoundedRectangleBorder(
                                                          borderRadius: BorderRadius.circular(12),
                                                        ),
                                                      ),
                                                      child: _otpLoading
                                                          ? const SizedBox(
                                                              height: 20,
                                                              width: 20,
                                                              child: CircularProgressIndicator(strokeWidth: 2),
                                                            )
                                                          : const Text('Send OTP'),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 16),
                                              SizedBox(
                                                height: 52,
                                                child: FilledButton.icon(
                                                  onPressed: _otpLoading ? null : _verifyOtpAndLogin,
                                                  icon: _otpLoading
                                                      ? const SizedBox(
                                                          height: 20,
                                                          width: 20,
                                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                                        )
                                                      : const Icon(Icons.verified_user),
                                                  label: const Text('Verify & Login'),
                                                  style: FilledButton.styleFrom(
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius: BorderRadius.circular(12),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  );
                                },
                                icon: const Icon(Icons.sms_outlined),
                                label: const Text('Login with OTP'),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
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
