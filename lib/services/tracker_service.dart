import 'dart:async';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'background_task.dart';
import '../models/location_data.dart';
import 'api_service.dart';

class TrackerService {
  static const String _intervalKey = 'tracking_interval';
  static const String _activeKey = 'tracking_active';

  static int _intervalSeconds = 15;
  static bool _isTracking = false;
  static Timer? _uiTimer;

  static LocationData? _lastLocation;
  static int _updateCount = 0;

  static bool get isTracking => _isTracking;
  static int get updateCount => _updateCount;
  static LocationData? get lastLocation => _lastLocation;

  static void Function()? onUpdate;

  static Future<void> _refreshFromStorage() async {
    final lat = await FlutterForegroundTask.getData<double>(key: 'last_lat');
    final lng = await FlutterForegroundTask.getData<double>(key: 'last_lng');
    if (lat != null && lng != null) {
      _lastLocation = LocationData(
        latitude: lat,
        longitude: lng,
        accuracy: await FlutterForegroundTask.getData<double>(key: 'last_accuracy'),
        altitude: await FlutterForegroundTask.getData<double>(key: 'last_altitude'),
      );
    }
    _updateCount = await FlutterForegroundTask.getData<int>(key: 'update_count') ?? 0;
  }

  static Future<void> startTracking() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) return;

    _isTracking = true;

    if (ApiService.sessionCookie != null) {
      await FlutterForegroundTask.saveData(key: 'session_cookie', value: (ApiService.sessionCookie ?? "") as Object);
    }
    await FlutterForegroundTask.saveData(key: 'base_url', value: ApiService.baseUrl);
    await FlutterForegroundTask.saveData(key: 'update_count', value: 0);

    await FlutterForegroundTask.startService(
      serviceId: 888,
      notificationTitle: '📍 GPS Tracker',
      notificationText: 'Tracking active · every ${_intervalSeconds}s',
      callback: gpsTaskHandler,
    );

    _uiTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _refreshFromStorage().then((_) => onUpdate?.call());
    });

    await _saveState();
    await _refreshFromStorage();
    onUpdate?.call();
  }

  static Future<void> stopTracking() async {
    _isTracking = false;
    _uiTimer?.cancel();
    _uiTimer = null;

    await FlutterForegroundTask.stopService();

    _lastLocation = null;
    _updateCount = 0;
    await _saveState();
    onUpdate?.call();
  }

  static Future<void> setInterval(int seconds) async {
    _intervalSeconds = seconds;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_intervalKey, seconds);

    if (_isTracking) {
      await FlutterForegroundTask.updateService(
        foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.repeat(_intervalSeconds * 1000),
          autoRunOnBoot: false,
          autoRunOnMyPackageReplaced: false,
          allowWakeLock: true,
          allowWifiLock: true,
        ),
        notificationText: 'Tracking active · every ${_intervalSeconds}s',
      );
    }
  }

  static Future<int> getSavedInterval() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_intervalKey) ?? 15;
  }

  static Future<void> _saveState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_activeKey, _isTracking);
    await prefs.setInt(_intervalKey, _intervalSeconds);
  }

  static Future<void> restoreState() async {
    final prefs = await SharedPreferences.getInstance();
    _intervalSeconds = prefs.getInt(_intervalKey) ?? 15;
    final wasActive = prefs.getBool(_activeKey) ?? false;
    if (wasActive) {
      await startTracking();
    }
    await _refreshFromStorage();
    onUpdate?.call();
  }
}
