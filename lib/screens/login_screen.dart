import 'package:flutter/foundation.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config.dart';
import '../services/google_auth.dart';
import '../services/update_service.dart';
import '../state/auth_provider.dart';
import '../theme.dart';
import '../widgets/brand_footer.dart';
import '../widgets/ezzy_logo.dart';
import '../widgets/motion.dart';
import '../widgets/update_dialog.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.updates, this.google, this.showGoogle = AppConfig.googleLogin});

  /// Where newer versions are looked up; tests pass a fake.
  final UpdateService? updates;

  /// Google sign-in in the browser; tests pass a fake.
  final GoogleAuth? google;
  final bool showGoogle;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  // Debug builds prefill the test driver's user name; the password is
  // never kept in the code. Release builds (kDebugMode == false) start blank.
  final _email = TextEditingController(text: kDebugMode ? 'testdriver' : '');
  final _password = TextEditingController();
  bool _showPassword = false;
  UpdateInfo? _update;

  @override
  void initState() {
    super.initState();
    // A remembered email from a previous successful sign-in takes over the
    // username field (the password still needs entering).
    context.read<AuthProvider>().loadLastEmail().then((email) {
      if (!mounted || email == null || email.isEmpty) return;
      _email.text = email;
    });
    _checkForUpdate();
  }

  /// Looks for a newer version without bothering the driver: when the check
  /// fails, signing in matters more, so nothing is shown.
  Future<void> _checkForUpdate() async {
    // Updates are APK files, so only Android can install them.
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final info = await (widget.updates ?? UpdateService.instance).checkForUpdate();
      if (mounted && info != null) setState(() => _update = info);
    } catch (_) {}
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Haptics.selection();
      context.read<AuthProvider>().login(_email.text, _password.text);
    }
  }

  void _googleSignIn() {
    Haptics.selection();
    context.read<AuthProvider>().loginWithGoogle((widget.google ?? GoogleAuth()).authorize);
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [EzzyColors.navy, EzzyColors.navyGradient],
          ),
        ),
        child: SafeArea(
          child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(children: [
                const EzzyLogo(size: 80),
                const SizedBox(height: 16),
                Text('EZZYGO Delivery',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Colors.white)),
                const SizedBox(height: 4),
                const Text('WAY WISHES REACH YOU',
                    style: TextStyle(color: Colors.white70, letterSpacing: 1.5, fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 32),
                if (_update case final update?) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        const Icon(Icons.system_update, color: EzzyColors.warning),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text('New version ${update.version} is available',
                              style: TextStyle(fontWeight: FontWeight.w700, color: context.ez.textStrong)),
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                          onPressed: () => showUpdateDialog(context, update),
                          child: const Text('Update'),
                        ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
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
                          obscureText: !_showPassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              tooltip: _showPassword ? 'Hide password' : 'Show password',
                              icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
                              onPressed: () => setState(() => _showPassword = !_showPassword),
                            ),
                          ),
                          validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (auth.error != null) ...[
                          const SizedBox(height: 12),
                          Text(auth.error!,
                              style: const TextStyle(color: EzzyColors.danger, fontWeight: FontWeight.w600)),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: auth.isLoading ? null : _submit,
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                          child: auth.isLoading
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Sign In'),
                        ),
                        if (widget.showGoogle) ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: auth.isLoading ? null : _googleSignIn,
                            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                            icon: const FaIcon(FontAwesomeIcons.google, size: 18),
                            label: const Text('Continue with Google'),
                          ),
                        ],
                        TextButton(
                          onPressed: _forgotPassword,
                          child: const Text('Forgot password?'),
                        ),
                        if (kDebugMode) ...[
                          const SizedBox(height: 16),
                          Text('Debug build — enter your driver credentials',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: context.ez.textFaint)),
                        ],
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const BrandFooter(),
              ]),
            ),
          ),
        ),
      ),
      ),
    ),
    );
  }
}
