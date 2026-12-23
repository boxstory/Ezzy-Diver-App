import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../state/auth_provider.dart';
import '../theme.dart';
import '../widgets/ezzy_logo.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  // Debug builds prefill the test driver's credentials so Sign In can be tapped
  // without typing. Release builds (kDebugMode == false) start blank.
  final _email = TextEditingController(text: kDebugMode ? 'testdriver' : '');
  final _password = TextEditingController(text: kDebugMode ? 'TestDriver@123' : '');

  @override
  void initState() {
    super.initState();
    // A remembered email from a previous successful sign-in takes over the
    // username field (the password still needs entering).
    context.read<AuthProvider>().loadLastEmail().then((email) {
      if (!mounted || email == null || email.isEmpty) return;
      _email.text = email;
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      context.read<AuthProvider>().login(_email.text, _password.text);
    }
  }

  void _forgotPassword() {
    launchUrl(
      Uri.parse('https://ezzydelivery.qa/password/reset/request/'),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(children: [
                const EzzyLogo(size: 80),
                const SizedBox(height: 16),
                Text('EZZY Delivery', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('WAY WISHES REACH YOU',
                    style: TextStyle(color: context.ez.textMuted, letterSpacing: 1, fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 32),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Form(
                      key: _form,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(labelText: 'Email or username', border: OutlineInputBorder()),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your email or username' : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _password,
                          obscureText: true,
                          decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                          validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (auth.error != null) ...[
                          const SizedBox(height: 12),
                          Text(auth.error!, style: const TextStyle(color: Colors.red)),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: auth.isLoading ? null : _submit,
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                          child: auth.isLoading
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Sign In'),
                        ),
                        TextButton(
                          onPressed: _forgotPassword,
                          child: const Text('Forgot password?'),
                        ),
                        if (kDebugMode) ...[
                          const SizedBox(height: 16),
                          const Text('Debug build — enter your driver credentials',
                              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
                        ],
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
