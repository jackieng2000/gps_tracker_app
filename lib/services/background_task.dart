import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'api_service.dart';

@pragma('vm:entry-point')
void gpsTaskHandler() {
  FlutterForegroundTask.setTaskHandler(GpsTaskHandler());
}

class GpsTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {
    Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 10),
      ),
    ).then((position) async {
      // Read session cookie and base URL from package storage
      final sessionCookie =
          await FlutterForegroundTask.getData<String>(key: 'session_cookie');
      final baseUrl =
          await FlutterForegroundTask.getData<String>(key: 'base_url') ??
              ApiService.defaultBaseUrl;

      // Send using raw method with explicit session
      final success = await ApiService.sendLocationRaw(
        baseUrl: baseUrl,
        sessionCookie: sessionCookie,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: position.accuracy,
        altitude: position.altitude,
      );

      if (success) {
        // Save data for UI to read
        await FlutterForegroundTask.saveData(
            key: 'last_lat', value: position.latitude);
        await FlutterForegroundTask.saveData(
            key: 'last_lng', value: position.longitude);
        await FlutterForegroundTask.saveData(
            key: 'last_accuracy', value: position.accuracy);
        await FlutterForegroundTask.saveData(
            key: 'last_altitude', value: position.altitude);
        final count =
            await FlutterForegroundTask.getData<int>(key: 'update_count') ?? 0;
        await FlutterForegroundTask.saveData(
            key: 'update_count', value: count + 1);
      }
    }).catchError((_) {});
  }

  @override
  Future<void> onDestroy(DateTime timestamp) async {}
}
