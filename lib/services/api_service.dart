import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/location_data.dart';
import '../models/server_preset.dart';

class ApiService {
  /// Server used until the user picks another one on the login screen.
  static const String defaultBaseUrl =
      'https://refurbish-vertical-ramrod.ngrok-free.dev';

  static String _baseUrl = defaultBaseUrl;
  static String? _sessionCookie;
  static String? _csrftoken;

  static String get baseUrl => _baseUrl;
  static bool get isLoggedIn => _sessionCookie != null;

  /// Point the app at [url]; a blank or unusable value falls back to
  /// [defaultBaseUrl] so requests never go to a half-typed host.
  static void setBaseUrl(String url) {
    final normalized = normalizeServerUrl(url);
    _baseUrl = normalized.isEmpty ? defaultBaseUrl : normalized;
  }

  /// [setBaseUrl] plus "remember it": the next launch starts on this server.
  static Future<void> saveBaseUrl(String url) async {
    setBaseUrl(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_url', _baseUrl);
  }

  static void setToken(String token) {
    _sessionCookie = token;
  }

  static String? get sessionCookie => _sessionCookie;
  static String? get csrftoken => _csrftoken;

  /// Restore saved session from SharedPreferences
  static Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    _sessionCookie = prefs.getString('session_token');
    final savedUrl = prefs.getString('server_url');
    if (savedUrl != null) {
      // Normalized so an old, hand-typed value ("host:8000/") still resolves.
      setBaseUrl(savedUrl);
    }
  }

  /// Build cookie header string
  static Map<String, String> _cookieHeaders() {
    final map = <String, String>{};
    if (_sessionCookie != null) {
      map['Cookie'] = _sessionCookie!;
    }
    if (_csrftoken != null) {
      map['X-CSRFToken'] = _csrftoken!;
    }
    map['Content-Type'] = 'application/json';
    return map;
  }

  /// Parse Set-Cookie header and merge cookies
  static void _parseCookies(String? setCookie) {
    if (setCookie == null) return;
    final cookies = setCookie.split(',');
    for (var cookie in cookies) {
      cookie = cookie.trim();
      if (cookie.isEmpty) continue;
      final parts = cookie.split(';');
      if (parts.isEmpty) continue;
      final nv = parts[0].trim();
      if (nv.startsWith('sessionid=')) {
        _sessionCookie = nv;
      } else if (nv.startsWith('csrftoken=')) {
        _csrftoken = nv.split('=')[1];
      }
    }
  }

  /// Send GPS location to server (standalone - for background isolate use)
  static Future<bool> sendLocationRaw({
    required String baseUrl,
    required String? sessionCookie,
    required double latitude,
    required double longitude,
    double? accuracy,
    double? altitude,
  }) async {
    try {
      final headers = <String, String>{
        'Content-Type': 'application/json',
      };
      if (sessionCookie != null) {
        headers['Cookie'] = sessionCookie;
        headers['X-CSRFToken'] = '*'; // Session auth bypasses CSRF for API
      }

      final response = await http.post(
        Uri.parse('$baseUrl/location/update/'),
        headers: headers,
        body: jsonEncode({
          'latitude': latitude,
          'longitude': longitude,
          'accuracy': accuracy,
          'altitude': altitude,
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  /// Send GPS location to server (uses stored session)
  static Future<bool> sendLocation(LocationData location) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/location/update/'),
        headers: _cookieHeaders(),
        body: jsonEncode(location.toJson()),
      );
      if (response.statusCode == 200) {
        _parseCookies(response.headers['set-cookie']);
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Login and get session cookie
  static Future<bool> login(String username, String password) async {
    try {
      var response = await http.get(Uri.parse('$_baseUrl/accounts/login/'));
      _parseCookies(response.headers['set-cookie']);

      String html = response.body;
      RegExp exp = RegExp(r'name="csrfmiddlewaretoken" value="([^"]+)"');
      Match? match = exp.firstMatch(html);
      String csrfToken = match?.group(1) ?? '';

      response = await http.post(
        Uri.parse('$_baseUrl/accounts/login/'),
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'Referer': '$_baseUrl/accounts/login/',
          'Cookie': 'csrftoken=$csrfToken',
        },
        body: {
          'csrfmiddlewaretoken': csrfToken,
          'login': username,
          'password': password,
          'remember': 'on',
        },
      );

      _parseCookies(response.headers['set-cookie']);

      if (_sessionCookie != null && _sessionCookie!.contains('sessionid')) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('session_token', _sessionCookie!);
        await prefs.setString('last_username', username);
        await prefs.setString('server_url', _baseUrl);
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Sign in with a Google ID token and open a Django session.
  ///
  /// The token comes from [GoogleAuthService.signIn].  Returns `null` on success
  /// (the session cookie is then saved for [restoreSession]) or a
  /// user-presentable error message on failure.
  static Future<String?> loginWithGoogle(String idToken) async {
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/api/auth/google/token/'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'id_token': idToken}),
          )
          .timeout(const Duration(seconds: 20));

      _parseCookies(response.headers['set-cookie']);

      if (response.statusCode == 200) {
        if (_sessionCookie == null || !_sessionCookie!.contains('sessionid')) {
          return 'The server accepted the Google account but returned no session.';
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('session_token', _sessionCookie!);
        await prefs.setString('server_url', _baseUrl);
        final username = _jsonField(response.body, 'username');
        if (username != null) {
          await prefs.setString('last_username', username);
        }
        return null;
      }

      return _jsonField(response.body, 'error') ??
          'Google sign-in failed (HTTP ${response.statusCode}).';
    } catch (e) {
      return 'Could not reach the server. Check the Server URL and your connection.';
    }
  }

  /// Read a string field out of a JSON object body, or null if it is not there.
  static String? _jsonField(String body, String field) {
    try {
      final data = jsonDecode(body);
      if (data is Map && data[field] is String) {
        final value = data[field] as String;
        return value.isEmpty ? null : value;
      }
    } catch (e) {
      // Not JSON (an HTML error page, an empty body, ...): no field to read.
    }
    return null;
  }

  static Future<void> logout() async {
    _sessionCookie = null;
    _csrftoken = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('session_token');
  }

  static Future<List<OtherUserPosition>> getLocations() async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/location/api/locations/'),
        headers: _cookieHeaders(),
      );
      if (response.statusCode == 200) {
        _parseCookies(response.headers['set-cookie']);
        final data = jsonDecode(response.body);
        final list = (data['locations'] as List);
        return list.map((e) => OtherUserPosition.fromJson(e)).toList();
      }
    } catch (e) {
      // Network, decoding and auth errors are all surfaced to the caller as an
      // empty list (the map simply shows no other users).
    }
    return [];
  }
}
