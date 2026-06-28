import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/location_data.dart';

class ApiService {
  static String _baseUrl = "https://refurbish-vertical-ramrod.ngrok-free.dev";
  static String? _sessionCookie;
  static String? _csrftoken;

  static String get baseUrl => _baseUrl;
  static bool get isLoggedIn => _sessionCookie != null;

  static void setBaseUrl(String url) {
    _baseUrl = url;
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
      _baseUrl = savedUrl;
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
    } catch (e) {}
    return [];
  }
}
