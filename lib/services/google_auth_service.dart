import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import 'api_service.dart';

/// A Google sign-in problem whose [message] is safe (and useful) to show users.
class GoogleSignInFailure implements Exception {
  const GoogleSignInFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Native "Continue with Google" support.
///
/// The app cannot run allauth's browser redirect flow, so it uses the platform
/// Google Sign-In plugin instead:
///
/// 1. [signIn] opens the account picker and collects a Google **ID token**.
/// 2. [ApiService.loginWithGoogle] posts that token to the Django backend, which
///    verifies the signature and audience before opening a session.
///
/// The OAuth client id is *not* hardcoded: it is read from the backend
/// (`GET /api/auth/google/`), so changing it only means editing the server's
/// `.env` - no app rebuild required.
class GoogleAuthService {
  GoogleAuthService._();

  /// Package name from `android/app/build.gradle`. Google matches it against the
  /// Android OAuth client that makes the native picker usable.
  static const String androidPackageName = 'com.gpstracker.gps_tracker_app';

  /// SHA-1 of `~/.android/debug.keystore`, the certificate this repo signs debug
  /// *and* release builds with (see `android/app/build.gradle`). It is only ever
  /// printed inside a sign-in error message; keep it in sync with the README and
  /// with the Android OAuth client in the Google Cloud console.
  static const String debugSigningSha1 =
      '4D:3E:44:A9:AA:BB:AF:06:39:2B:E8:9A:B1:69:96:92:9D:0B:C3:90';

  /// The public **web** OAuth client id, fetched once from the backend.
  static String? _serverClientId;
  static GoogleSignIn? _googleSignIn;

  /// Forget the cached client id. Call this when the server URL changes.
  static void reset() {
    _serverClientId = null;
    _googleSignIn = null;
  }

  /// Runs the native Google account picker and returns a Google ID token.
  ///
  /// Returns `null` when the user simply dismissed the picker. Every other
  /// problem is thrown as [GoogleSignInFailure].
  static Future<String?> signIn() async {
    final googleSignIn = await _client();

    final GoogleSignInAccount? account;
    try {
      account = await googleSignIn.signIn();
    } catch (error) {
      // Not every ROM/plugin version wraps the Play services failure in a
      // PlatformException, so the type is not assumed here: an unmapped error
      // would otherwise reach the login screen as the opaque
      // "Google sign-in failed: c2.d: 10:".
      throw GoogleSignInFailure(_advice(error));
    }
    if (account == null) return null; // cancelled by the user

    final GoogleSignInAuthentication authentication;
    try {
      authentication = await account.authentication;
    } catch (error) {
      throw GoogleSignInFailure(_advice(error));
    }

    final idToken = authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const GoogleSignInFailure(
        'Google did not return an ID token. Check that the Android OAuth client '
        'for this app exists in the Google Cloud console.',
      );
    }
    return idToken;
  }

  static Future<GoogleSignIn> _client() async {
    final existing = _googleSignIn;
    if (existing != null) return existing;

    final clientId = _serverClientId ??= await fetchServerClientId();
    return _googleSignIn = GoogleSignIn(
      scopes: const <String>['email', 'profile'],
      serverClientId: clientId,
    );
  }

  /// Reads the public OAuth client id from the backend.
  ///
  /// It has to be the *web* client id: that is what makes Google include an ID
  /// token with `aud` set to it, and the backend verifies exactly that audience.
  static Future<String> fetchServerClientId({String? baseUrl}) async {
    final url = '${baseUrl ?? ApiService.baseUrl}/api/auth/google/';

    final http.Response response;
    try {
      response = await http.get(Uri.parse(url)).timeout(
            const Duration(seconds: 10),
          );
    } on TimeoutException {
      throw const GoogleSignInFailure(
        'The server did not answer in time. Check the Server URL above.',
      );
    } catch (_) {
      throw GoogleSignInFailure(
        'Cannot reach $url. Check the Server URL above and your connection.',
      );
    }

    if (response.statusCode == 503) {
      throw const GoogleSignInFailure(
        'Google sign-in is not configured on the server '
        '(set GOOGLE_CLIENT_ID in the Django .env).',
      );
    }
    if (response.statusCode != 200) {
      throw GoogleSignInFailure(
        'Google sign-in is unavailable (HTTP ${response.statusCode}). '
        'Check the Server URL above.',
      );
    }

    final Object? body;
    try {
      body = jsonDecode(response.body);
    } catch (_) {
      throw const GoogleSignInFailure('The server sent an unexpected reply.');
    }
    final clientId = body is Map<String, dynamic> ? body['client_id'] : null;
    if (clientId is! String || clientId.isEmpty) {
      throw const GoogleSignInFailure(
        'Google sign-in is not configured on the server.',
      );
    }
    return clientId;
  }

  /// Turns a plugin error into something a user (or a developer) can act on.
  ///
  /// Public (and annotated [visibleForTesting]) so `test/google_signin_errors_test.dart`
  /// can pin the wording of every known failure.
  @visibleForTesting
  static String describeFailure(PlatformException error) {
    final code = error.code.toLowerCase();
    final message = (error.message ?? '').toLowerCase();
    final details = '$code $message ${error.details ?? ''}'.toLowerCase();

    if (details.contains('network_error') || details.contains('network')) {
      return _needsInternet;
    }
    if (isDeveloperError(error)) {
      return _developerErrorAdvice;
    }
    if (details.contains('sign_in_canceled') || details.contains('canceled')) {
      return _cancelled;
    }
    if (details.contains('access_denied') || details.contains('12500')) {
      return _accessDeniedAdvice;
    }
    return 'Google sign-in failed: ${error.message ?? error.code}';
  }

  /// The same mapping for a plain exception string.
  ///
  /// Some devices (and plugin versions) let a non-[PlatformException] escape, so
  /// the raw `toString()` still has to produce the actionable text - otherwise
  /// the login screen can only repeat `c2.d: 10:`. It is public because
  /// `LoginScreen` calls it for any error that is not a [GoogleSignInFailure].
  static String describeRawFailure(String raw) {
    final text = raw.toLowerCase();
    if (text.contains('network')) return _needsInternet;
    if (isDeveloperErrorText(raw)) return _developerErrorAdvice;
    if (text.contains('access_denied') || text.contains('12500')) {
      return _accessDeniedAdvice;
    }
    if (text.contains('canceled') || text.contains('12501')) return _cancelled;
    return 'Google sign-in failed: $raw';
  }

  static String _advice(Object error) => error is PlatformException
      ? describeFailure(error)
      : describeRawFailure(error.toString());

  /// True for Google Play services' `DEVELOPER_ERROR` (API status 10), which is
  /// what an unregistered signing certificate or package name produces.
  ///
  /// R8 obfuscates the exception class, so the plugin's message is either
  /// `com.google.android.gms.common.api.ApiException: 10:` or just
  /// `c2.d: 10:` - matching the class name alone misses real failures, which is
  /// why the bare status number is used as well. It is only trusted when the
  /// plugin code is `sign_in_failed`, so unrelated "10" in another error cannot
  /// be mistaken for it.
  @visibleForTesting
  static bool isDeveloperError(PlatformException error) {
    final code = error.code.toLowerCase();
    final message = (error.message ?? '').toLowerCase();
    final details = '$code $message ${error.details ?? ''}'.toLowerCase();

    if (details.contains('developer_error')) return true;
    if (!code.contains('sign_in_failed')) return false;
    return _mentionsStatus10(message);
  }

  /// [isDeveloperError] for text that carries no plugin code.
  ///
  /// Without a code the bare number is only trusted in the Play services shape
  /// (`c2.d: 10:` / `ApiException: 10:`), which keeps `…: 110:` and
  /// `error: 210:` out.
  @visibleForTesting
  static bool isDeveloperErrorText(String raw) {
    final text = raw.toLowerCase();
    if (text.contains('developer_error')) return true;
    if (text.contains('sign_in_failed')) return _mentionsStatus10(text);
    return RegExp(r'[a-z0-9_.$]+:\s*10(:|\s*$)').hasMatch(text);
  }

  static bool _mentionsStatus10(String text) {
    final trimmed = text.trim();
    // "…ApiException: 10: " / "c2.d: 10:" and, on some builds, a bare trailing
    // "10". The leading group keeps "110:" or "210:" out of the match.
    return RegExp(r'(^|\D)10:').hasMatch(trimmed) ||
        RegExp(r'(^|\D)10$').hasMatch(trimmed);
  }

  static const String _cancelled = 'Google sign-in was cancelled.';
  static const String _needsInternet =
      'Google sign-in needs an internet connection.';
  static const String _accessDeniedAdvice =
      'Google refused the sign-in for this account. If the OAuth consent '
      'screen is in "Testing", add this Google account as a test user.';
  static const String _developerErrorAdvice =
      'Google rejected this build (DEVELOPER_ERROR, status 10). In the '
      'Google Cloud console, in the same project as the server client id, '
      'add an Android OAuth client for package $androidPackageName with '
      'SHA-1 $debugSigningSha1. If the OAuth consent screen is still in '
      '"Testing", add your Google account as a test user there too.';
}
