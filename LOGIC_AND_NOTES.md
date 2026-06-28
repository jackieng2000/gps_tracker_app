# GPS Tracker Flutter App — Logic Flow & Background Job Notes

## Overview

This app sends GPS coordinates from an Android phone to a Django server at regular intervals, even when the screen is off. It uses `flutter_foreground_task` to run a persistent background service.

---

## App Entry Flow (main.dart)

```
main()
 ├── FlutterForegroundTask.init()           // Configure notification channel + default interval (15s)
 ├── FlutterForegroundTask.initCommunicationPort()  // Enable isolate-to-UI communication
 ├── ApiService.restoreSession()            // Load saved session cookie from SharedPreferences
 └── runApp(GpsTrackerApp)
      └── AppEntry
           └── _checkLogin()
                ├── Read saved server URL + session token from SharedPreferences
                ├── TrackerService.restoreState()  // Resume tracking if was active
                └── Show LoginScreen or MainScreen (TrackerScreen)
```

## TrackerService (services/tracker_service.dart)

This is the bridge between UI and the background isolate.

### Key State (static variables)

| Variable | Type | Purpose |
|----------|------|---------|
| `_isTracking` | `bool` | Whether tracking is active |
| `_intervalSeconds` | `int` | Current interval (default 15) |
| `_updateCount` | `int` | Number of GPS updates sent (read from background storage) |
| `_lastLocation` | `LocationData?` | Last known coordinates (read from background storage) |
| `_uiTimer` | `Timer?` | UI timer that refreshes display from storage every 2s |

### Methods

#### `startTracking()`
1. Request location permission if not granted
2. Save session cookie + base URL into `FlutterForegroundTask` storage (for background isolate to read)
3. Reset update count to 0
4. Call `FlutterForegroundTask.startService()` — this launches the background isolate
5. Start a 2-second UI timer to poll `_refreshFromStorage()` for new data
6. Save state to `SharedPreferences` (so it can resume on app restart)

#### `stopTracking()`
1. Cancel UI timer
2. Call `FlutterForegroundTask.stopService()` — kills the background isolate
3. Reset local state

#### `setInterval(seconds)`
1. Save to `SharedPreferences`
2. If tracking, call `FlutterForegroundTask.updateService()` with new `ForegroundTaskOptions` containing the new interval in milliseconds
3. Also update notification text

#### `restoreState()`
Called on app startup:
1. Read saved interval from `SharedPreferences`
2. If was tracking, call `startTracking()` (which starts the foreground service)
3. Refresh display from storage

#### `_refreshFromStorage()`
Reads data written by the background isolate using `FlutterForegroundTask.getData()`:
- `last_lat`, `last_lng`, `last_accuracy`, `last_altitude`
- `update_count`

---

## Background Isolate (services/background_task.dart)

This runs in a **completely separate Dart isolate**. It has NO access to the UI.

### Entry Point

```dart
@pragma('vm:entry-point')
void gpsTaskHandler() {
  FlutterForegroundTask.setTaskHandler(GpsTaskHandler());
}
```

The `@pragma('vm:entry-point')` annotation is **required** — without it, the Dart compiler will tree-shake this function away since it's never called from main code.

### GpsTaskHandler (extends TaskHandler)

| Method | When Called | What It Does |
|--------|-------------|--------------|
| `onStart()` | When the foreground service starts | Nothing (setup not needed) |
| `onRepeatEvent()` | Every N milliseconds (set by `eventAction`) | **Core logic** — get GPS, send to server, save to storage |
| `onDestroy()` | When service stops | Nothing |

### onRepeatEvent() Logic (every interval)

```
1. Geolocator.getCurrentPosition(accuracy: high, timeLimit: 10s)
2. Read session_cookie and base_url from package storage
3. Call ApiService.sendLocationRaw() with the session cookie
4. If HTTP 200:
   - Save lat, lng, accuracy, altitude to package storage
   - Increment update_count in package storage
```

### Important: Session Cookie

The background isolate **cannot** use the same `ApiService` singleton as the UI because it runs in a different isolate (different memory space). Instead:
- Before starting the service, `TrackerService.startTracking()` saves `session_cookie` and `base_url` into `FlutterForegroundTask` storage
- On each `onRepeatEvent()`, the background task reads them back and uses `ApiService.sendLocationRaw()` which accepts explicit parameters

---

## Cross-Isolate Communication

```
┌─────────────────────┐          ┌──────────────────────┐
│    Main Isolate      │          │  Background Isolate   │
│    (UI)              │          │  (TaskHandler)        │
│                      │          │                       │
│  startTracking() ────┼─────────►│  onStart()            │
│                      │          │                       │
│  (saves cookie &     │          │  onRepeatEvent() ─────┼──► GPS → Server
│   URL to storage)    │          │       │               │
│                      │          │  saves to storage    │
│  UI timer (2s) ──────┼─poll────►│  (lat, lng, count)   │
│                      │          │                       │
│  stopTracking() ─────┼─────────►│  onDestroy()          │
└─────────────────────┘          └──────────────────────┘
```

Data flows **one way**: background writes → storage, UI reads from storage. No direct function calls between isolates.

---

## API Endpoints Used

### POST /location/update/
Sends GPS data to server.
- Headers: `Cookie: sessionid=...`, `Content-Type: application/json`
- Body: `{"latitude": ..., "longitude": ..., "accuracy": ..., "altitude": ...}`
- Success response: HTTP 200
- If session expired: HTTP 302 (redirect to login) — background silently fails

### GET /location/api/locations/
Used by Map screen (currently removed) to get all users' positions.

---

## Key Files

| File | Purpose |
|------|---------|
| `lib/main.dart` | App entry, notification config, login check |
| `lib/services/tracker_service.dart` | UI-side service management, interval control |
| `lib/services/background_task.dart` | Background isolate — GPS + send logic |
| `lib/services/api_service.dart` | HTTP client with session cookie management |
| `lib/screens/tracker_screen.dart` | Main UI — status, coordinates, interval selector, start/stop |
| `lib/screens/login_screen.dart` | Login page (username/password) |
| `lib/models/location_data.dart` | Data classes for location and user positions |

---

## Important Notes

### 1. @pragma('vm:entry-point') is Mandatory
Without this, the background callback function will be removed during compilation (tree-shaking). The app will still build and run, but the service won't do anything.

### 2. Background Isolate Has No Plugin Context
The background isolate cannot use `SharedPreferences` directly. Use `FlutterForegroundTask.saveData()` / `getData()` for cross-isolate storage. Only primitives (int, double, String, bool) can be stored this way.

### 3. Foreground Service Notification
Android requires a visible notification for foreground services. The notification:
- Channel: `gps_tracker_channel`
- Shows: "📍 GPS Tracker — Tracking active · every Xs"

### 4. Android 14+ Requirements
The AndroidManifest.xml must declare:
```xml
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION" />
<service
    android:name="com.pravera.flutter_foreground_task.service.ForegroundService"
    android:foregroundServiceType="location|dataSync"
    android:exported="false" />
```

### 5. Interval vs Event Action
The interval is set via `ForegroundTaskEventAction.repeat(milliseconds)`. To change it while running, call `FlutterForegroundTask.updateService()` with new `ForegroundTaskOptions` containing a new `eventAction`. A simple `restartService()` does NOT change the interval.

### 6. Battery Optimization
On Xiaomi/Huawei/Oppo phones, the user may need to:
- Disable battery optimization for the app
- Grant "Allow all the time" location permission
- Allow autostart in the system settings

The foreground service notification helps, but manufacturer-specific battery saving can still interfere.

### 7. Silent Failure
`onRepeatEvent()` catches all errors silently. If GPS fails (timeout, no signal), or the server is unreachable, the task simply waits for the next interval and tries again. No error is shown to the user.

### 8. Reboot Recovery
The service is configured with `autoRunOnBoot: false`. On app restart, `TrackerService.restoreState()` reads the saved state from `SharedPreferences` and resumes tracking if it was active.
