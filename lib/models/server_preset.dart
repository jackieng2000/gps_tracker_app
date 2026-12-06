/// A GPS Tracker backend the user can pick without typing anything.
///
/// The preset list is shared by the login screen (first run) and the settings
/// screen (moving an existing install), so the two can never drift apart.
class ServerPreset {
  const ServerPreset({
    required this.id,
    required this.label,
    required this.url,
    required this.description,
  });

  /// Stable identifier - also used to build the widget key
  /// (`server-preset-lan`), so tests can tap a specific chip.
  final String id;

  /// Text shown on the chip.
  final String label;

  /// Base URL of the server: scheme included, no trailing slash.
  final String url;

  /// One line explaining when this preset is the right choice.
  final String description;
}

/// The servers offered next to the free-text URL field.
///
/// * `lan` - the Django dev server on the same Wi-Fi (fast, only at home).
/// * `ngrok` - the public tunnel in front of that server (also works on mobile
///   data, but only while the tunnel is running).
///
/// Anything else - a laptop on another network, a real domain, an ngrok URL
/// from a different session - is typed into the URL field.
const List<ServerPreset> kServerPresets = <ServerPreset>[
  ServerPreset(
    id: 'lan',
    label: 'Home Wi-Fi',
    url: 'http://192.168.1.114:8000',
    description: 'Django dev server on the same Wi-Fi network',
  ),
  ServerPreset(
    id: 'ngrok',
    label: 'ngrok',
    url: 'https://refurbish-vertical-ramrod.ngrok-free.dev',
    description: 'Public ngrok tunnel - also works on mobile data',
  ),
];

final RegExp _ipv4 = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');

/// Clean up a hand-typed server URL.
///
/// `192.168.1.114:8000`, ` localhost:8000/ `, `my.server.tld` and
/// `https://x.dev//` all become a scheme-qualified URL without a trailing
/// slash. A blank, host-less or unparsable value becomes `''` so callers can
/// say "enter a server URL" instead of quietly talking to the wrong host.
String normalizeServerUrl(String raw) {
  var url = raw.trim();
  if (url.isEmpty) return '';

  if (!url.contains('://')) {
    // A bare IPv4 address or localhost is almost always the LAN Django dev
    // server, which speaks plain HTTP; anything else is assumed to be public
    // and therefore HTTPS (ngrok, a real domain, ...).
    final host = url.split('/').first.split(':').first;
    final isLocal = host == 'localhost' || _ipv4.hasMatch(host);
    url = '${isLocal ? 'http' : 'https'}://$url';
  }

  while (url.endsWith('/')) {
    url = url.substring(0, url.length - 1);
  }

  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return '';
  return url;
}

/// The preset whose URL equals [url], or `null` for a custom value.
ServerPreset? serverPresetFor(String url) {
  final normalized = normalizeServerUrl(url);
  if (normalized.isEmpty) return null;
  for (final preset in kServerPresets) {
    if (preset.url == normalized) return preset;
  }
  return null;
}
