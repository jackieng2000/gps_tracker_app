import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/server_preset.dart';
import '../services/api_service.dart';
import '../services/google_auth_service.dart';
import '../widgets/server_url_field.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _serverUrlController = TextEditingController();
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _serverUrlController.text = ApiService.baseUrl;
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _serverUrlController.dispose();
    super.dispose();
  }

  /// Inline error text when the Server URL field cannot be used, else `null`.
  String? _serverUrlError() {
    if (normalizeServerUrl(_serverUrlController.text).isEmpty) {
      return 'Enter a server URL, e.g. ${kServerPresets.first.url}';
    }
    return null;
  }

  /// Keep the chip highlight in sync and remember a usable URL immediately, so
  /// a failed sign-in does not fall back to the default server next launch.
  void _onServerUrlChanged(String value) {
    if (_error != null) setState(() => _error = null);
    if (normalizeServerUrl(value).isNotEmpty) {
      ApiService.saveBaseUrl(value);
    }
  }

  Future<void> _login() async {
    final urlError = _serverUrlError();
    if (urlError != null) {
      setState(() => _error = urlError);
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    // Point the app at (and remember) the server the user picked.
    await ApiService.saveBaseUrl(_serverUrlController.text);

    bool success = await ApiService.login(
      _usernameController.text.trim(),
      _passwordController.text,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);
    if (!success) {
      setState(() => _error = 'Login failed. Check username/password.');
      return;
    }

    // Save last username
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_username', _usernameController.text.trim());

    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/home');
  }

  /// Sign in with the phone's Google account instead of a username/password.
  Future<void> _loginWithGoogle() async {
    final urlError = _serverUrlError();
    if (urlError != null) {
      setState(() => _error = urlError);
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    // The Google client id is fetched from the server, so a changed Server URL
    // must neither be ignored nor reuse the previously cached one.
    await ApiService.saveBaseUrl(_serverUrlController.text);
    GoogleAuthService.reset();

    String? error;
    try {
      final idToken = await GoogleAuthService.signIn();
      if (idToken == null) {
        // The user closed the account picker: not an error, just stop.
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      error = await ApiService.loginWithGoogle(idToken);
    } on GoogleSignInFailure catch (failure) {
      error = failure.message;
    } catch (e) {
      // Anything the plugin throws that is not a PlatformException still goes
      // through the same advice, so "c2.d: 10:" never reaches the user raw.
      error = GoogleAuthService.describeRawFailure(e.toString());
    }

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _error = error;
    });
    if (error != null) return;

    // ApiService.loginWithGoogle() already stored the session, server URL and
    // username, so the next launch can skip this screen.
    Navigator.pushReplacementNamed(context, '/home');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Logo
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.deepPurple.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.location_on,
                    size: 64,
                    color: Colors.deepPurple,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'GPS Tracker',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 24),

                // Server URL: the two known servers, or free text
                ServerUrlField(
                  controller: _serverUrlController,
                  enabled: !_isLoading,
                  onChanged: _onServerUrlChanged,
                ),
                const SizedBox(height: 12),

                // Username
                TextField(
                  controller: _usernameController,
                  decoration: InputDecoration(
                    labelText: 'Username',
                    prefixIcon: const Icon(Icons.person_outline, size: 20),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 12),

                // Password
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline, size: 20),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _login(),
                ),
                const SizedBox(height: 20),

                // Error message
                if (_error != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            color: Colors.red, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_error != null) const SizedBox(height: 16),

                // Login button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _login,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Sign In',
                            style: TextStyle(fontSize: 16),
                          ),
                  ),
                ),

                // --- Google Sign-In -------------------------------------
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'or',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton.icon(
                    key: const Key('google-sign-in-button'),
                    onPressed: _isLoading ? null : _loginWithGoogle,
                    icon: const _GoogleGlyph(),
                    label: const Text(
                      'Continue with Google',
                      style: TextStyle(fontSize: 16),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.black87,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: Colors.grey.shade400),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small, asset-free "G" badge so no image files have to be bundled.
class _GoogleGlyph extends StatelessWidget {
  const _GoogleGlyph();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: const Text(
        'G',
        style: TextStyle(
          fontSize: 14,
          height: 1,
          fontWeight: FontWeight.bold,
          color: Color(0xFF4285F4),
        ),
      ),
    );
  }
}
