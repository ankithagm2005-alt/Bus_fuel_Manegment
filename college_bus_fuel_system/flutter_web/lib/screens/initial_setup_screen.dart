import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_client.dart';
import '../services/auth_provider.dart';
import '../theme/gmu_theme.dart';

class InitialSetupScreen extends StatefulWidget {
  final VoidCallback onBackToLogin;

  const InitialSetupScreen({super.key, required this.onBackToLogin});

  @override
  State<InitialSetupScreen> createState() => _InitialSetupScreenState();
}

class _InitialSetupScreenState extends State<InitialSetupScreen> {
  final _fullNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  String _error = '';
  bool _loading = false;

  Future<void> _submit() async {
    setState(() => _error = '');
    if (_passwordCtrl.text != _confirmCtrl.text) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    if (_passwordCtrl.text.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters long.');
      return;
    }

    setState(() => _loading = true);
    try {
      await context.read<AuthProvider>().setupInitialAdmin(
            username: _usernameCtrl.text.trim(),
            email: _emailCtrl.text.trim(),
            fullName: _fullNameCtrl.text.trim(),
            phoneNumber: _phoneCtrl.text.trim(),
            password: _passwordCtrl.text,
          );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to initialize administrator account.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _emailCtrl.dispose();
    _usernameCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              GmuColors.maroonGradientTop,
              GmuColors.maroonGradientMid,
              GmuColors.maroonGradientBottom,
            ],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: Column(
                children: [
                  Image.asset('assets/images/gmu_emblem.png', height: 84),
                  const SizedBox(height: 8),
                  const Text(
                    'GM UNIVERSITY',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: GmuColors.gold, fontFamily: 'serif', letterSpacing: 1.5),
                  ),
                  const Text('Innovating Minds', style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, fontFamily: 'serif', color: Color(0xD9F6D782))),
                  const SizedBox(height: 4),
                  const Text('PRIMARY ADMINISTRATOR INITIAL SETUP', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xE6FECDD3), letterSpacing: 1.4)),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: GmuColors.goldMuted.withValues(alpha: 0.5), width: 2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_error.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: GmuColors.rose50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: GmuColors.rose200),
                            ),
                            child: Text(_error, style: const TextStyle(fontSize: 12, color: GmuColors.rose700)),
                          ),
                        _field('FULL NAME', _fullNameCtrl, 'Dr. Rajesh V'),
                        _field('OFFICIAL EMAIL', _emailCtrl, 'transport.admin@gmu.ac.in'),
                        _field('ADMIN USERNAME', _usernameCtrl, 'admin'),
                        _field('PHONE NUMBER', _phoneCtrl, '+91 8192 223344'),
                        _field('PASSWORD (MIN 8 CHARACTERS)', _passwordCtrl, '••••••••', obscure: true),
                        _field('CONFIRM PASSWORD', _confirmCtrl, '••••••••', obscure: true),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 44,
                          child: ElevatedButton(
                            onPressed: _loading ? null : _submit,
                            style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
                            child: Text(_loading ? 'Initializing Administrator...' : 'Create Administrator & Enter Portal', style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: widget.onBackToLogin,
                          child: const Text('Back to Sign In', style: TextStyle(color: GmuColors.maroon, fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl, String hint, {bool obscure = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: GmuColors.slate700)),
          const SizedBox(height: 4),
          TextField(
            controller: ctrl,
            obscureText: obscure,
            decoration: InputDecoration(hintText: hint),
          ),
        ],
      ),
    );
  }
}
