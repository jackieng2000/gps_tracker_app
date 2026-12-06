# gps_tracker_app

Flutter client for the Django GPS tracker in `../gpspj`. Shows your own live
position and the positions of other logged-in users on an **OpenStreetMap**
basemap.

## Map tiles (OpenStreetMap)

The map is rendered with [`flutter_map`](https://pub.dev/packages/flutter_map)
from OpenStreetMap's raster tile service. Everything that the
[OSM tile usage policy](https://operations.osmfoundation.org/policies/tiles/)
depends on lives in `lib/widgets/osm_layers.dart`:

| Requirement | Implementation |
| --- | --- |
| Tile URL | `https://tile.openstreetmap.org/{z}/{x}/{y}.png` (single host - the legacy `{s}.tile.openstreetmap.org` round-robin is discouraged by OSM operations) |
| Identifiable `User-Agent` | `Osm.userAgentPackageName` = `com.gpstracker.gps_tracker_app`, forwarded to the `User-Agent` header by `TileLayer.userAgentPackageName` |
| Visible attribution | `OsmAttribution` (`"© OpenStreetMap contributors"`, bottom-left of the map) - tapping it opens the ODbL copyright notice |
| Zoom limits | `Osm.minZoom` / `Osm.maxZoom` (2-19) clamp both the map and the tile layer |
| `INTERNET` permission | declared in `android/app/src/main/AndroidManifest.xml` so release builds can reach the tile server |

`test/osm_layers_test.dart` pins these rules, including a check that
`Osm.userAgentPackageName` still matches the Gradle `applicationId`.

Swapping to a different OSM-based provider (e.g. a self-hosted renderer or a
keyed vector style) only requires editing `lib/widgets/osm_layers.dart`.

Usage: open the **Map** tab in the bottom navigation (Tracker / Map /
Settings). The map polls `GET /location/api/locations/` every 10 s and centres
on your own position with the locate button.

## Server URL

The login screen and the Settings tab share one picker
(`lib/widgets/server_url_field.dart`): one chip per known server plus a text
field for everything else.

| Choice | URL | When it works |
| --- | --- | --- |
| **Home Wi-Fi** chip | `http://192.168.1.114:8000` | Django dev server on the same Wi-Fi (`python manage.py runserver 0.0.0.0:8000`) |
| **ngrok** chip | `https://refurbish-vertical-ramrod.ngrok-free.dev` | the public tunnel in front of that server - also on mobile data |
| Text field | anything | a production domain, another machine, an ngrok URL from a new session |

The presets live in `lib/models/server_preset.dart` (`kServerPresets`); adding a
`ServerPreset` there puts a chip on both screens. `ApiService.defaultBaseUrl`
must stay one of the presets, because it is the fallback when the field is empty.

`normalizeServerUrl()` cleans up hand-typed values before any request is made:

| Typed | Used as |
| --- | --- |
| `192.168.1.114:8000` | `http://192.168.1.114:8000` (bare IP / `localhost` implies HTTP) |
| `example.com` | `https://example.com` (any public host implies HTTPS) |
| `http://192.168.1.114:8000//` | `http://192.168.1.114:8000` (trailing slashes dropped) |
| *(blank)* / `http://` / `http://h:not-a-port` | rejected - the screen asks for a URL instead of sending a request |

The URL is written to `SharedPreferences['server_url']` as soon as it is valid,
not only after a successful sign-in, so a failed attempt no longer drops back to
the default server on the next launch. `ApiService.saveBaseUrl()` is the single
place that sets and persists it. The foreground service receives the address
when tracking starts, so changing it in Settings stops tracking - start it again
to report to the new server.

Home server unreachable from the phone? Bind it to all interfaces
(`runserver 0.0.0.0:8000`, not `127.0.0.1`) and let port 8000 through the
firewall. Tests: `test/server_url_test.dart`.

## Sign in with Google

The login screen offers two ways in:

* **Username / password** - the allauth form endpoint (`POST /accounts/login/`).
* **Continue with Google** - native Google Sign-In, no browser round-trip.

How the Google path works:

1. `lib/services/google_auth_service.dart` reads the public **web** OAuth client
   id from the backend (`GET /api/auth/google/`, served from `GOOGLE_CLIENT_ID`
   in the Django `.env`). It is never hardcoded in the app, so rotating it is a
   server-only change.
2. The [`google_sign_in`](https://pub.dev/packages/google_sign_in) plugin shows
   the phone's account picker and returns an OpenID Connect **ID token** whose
   `aud` claim is that web client id.
3. `ApiService.loginWithGoogle` posts the token to
   `POST /api/auth/google/token/`.
4. Django verifies signature (Google's published JWKS, RS256 only), audience,
   issuer, expiry and `email_verified` in `gpspj/location/google_auth.py`, then
   finds or creates the user by e-mail and opens a normal session. Every other
   API call keeps using that session cookie, exactly like a password login.

### Google Cloud Console setup (once per signing key)

1. Open <https://console.cloud.google.com/apis/credentials> in the project that
   owns `GOOGLE_CLIENT_ID` (currently project number `895598395813`).
2. **Create credentials -> OAuth client ID -> Android** with
   - Package name: `com.gpstracker.gps_tracker_app`
   - SHA-1: `4D:3E:44:A9:AA:BB:AF:06:39:2B:E8:9A:B1:69:96:92:9D:0B:C3:90`
     (the `~/.android/debug.keystore` certificate that this repo currently signs
     release builds with - see `android/app/build.gradle`)
3. **Create credentials -> OAuth client ID -> Web application** and put that id
   in `gpspj/.env` as `GOOGLE_CLIENT_ID` (plus `GOOGLE_CLIENT_SECRET`). It is the
   id the app fetches and passes as `serverClientId`.
4. If a token ever carries a *native* client id instead, allow-list it with
   `GOOGLE_EXTRA_CLIENT_IDS` (comma separated) in the same `.env`.

The backend needs `PyJWT` + `cryptography` for RS256 verification; both are in
`gpspj/requirements.txt`. Nothing else has to be installed - `google-auth` is
deliberately not a dependency.

### When the picker closes with an error

Google Play services reports these as `PlatformException(code: sign_in_failed)`;
`GoogleAuthService.describeFailure()` turns them into text the login screen can
show (`test/google_signin_errors_test.dart` pins the wording). Not every device
wraps the failure in a `PlatformException` - some let the raw
`c2.d: 10:` escape - so `describeRawFailure()` applies the same mapping to a
plain exception string, and both paths print the package name and SHA-1 that
Google expects. If you still see the bare `Google sign-in failed: c2.d: 10:`
text, the installed APK predates that code: reinstall the current build.

| What you see | Meaning | Fix |
| --- | --- | --- |
| `c2.d: 10:`, `ApiException: 10:`, `DEVELOPER_ERROR` | this build is not registered with Google | add the **Android** OAuth client from step 2 above; the class name is R8-obfuscated, so the app keys off the status number, not the name |
| the same status 10 with the client already created | wrong project, wrong package, or a different key signed the APK | the Android client must live in the *same* project as the web client id the server hands out; `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android \| grep SHA1` must print the registered fingerprint; `adb shell pm list packages \| grep gpstracker` must print `com.gpstracker.gps_tracker_app` |
| `error: 12500`, `access_denied` | the Google account is not allowed to use the app | on the OAuth consent screen, either add the account under **Test users** (app in "Testing") or publish the app |
| `12501` / "sign-in was cancelled" | the user closed the picker | nothing to fix |
| `network_error`, `7` | no connectivity | check the connection |
| `SERVICE_MISSING` / `SERVICE_VERSION_UPDATE_REQUIRED` | the device has no (current) Play services | use a device or an emulator image **with Google Play**, then update Play services |

Creating the Android client needs no rebuild: Play services looks the app up by
package name + signing certificate at sign-in time, so just tap *Continue with
Google* again. Only the **SHA-1 of the key that produced the installed APK**
counts, so an APK built on another machine (or signed with a real release key)
needs its own Android client id.

The server side can be checked without the phone:
`curl -s http://<server>:8000/api/auth/google/` must print the web client id
(`{"client_id": "..."}`) - `503` means `GOOGLE_CLIENT_ID` is missing from the
Django `.env`.

Tests: `test/login_google_test.dart` covers the button and the failure path;
`gpspj/location/tests.py` (`GoogleIdTokenVerificationTests`,
`GoogleSigningKeyCacheTests`, `GoogleTokenLoginEndpointTests`, ...) signs real
RS256 tokens with a local key pair to prove that expired, foreign-audience,
`alg: none`, HS256, unknown-key and unverified-email tokens are all rejected.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

