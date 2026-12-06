import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/tracker_service.dart';
import '../widgets/server_url_field.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _urlController = TextEditingController(text: ApiService.baseUrl);

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _logout() {
    // Stop tracking if active
    if (TrackerService.isTracking) {
      TrackerService.stopTracking();
    }
    ApiService.logout();
    Navigator.pushReplacementNamed(context, '/login');
  }

  /// Persist the URL field and move the app to that server from now on.
  Future<void> _saveServerUrl() async {
    final previous = ApiService.baseUrl;
    await ApiService.saveBaseUrl(_urlController.text);
    if (!mounted) return;

    final saved = ApiService.baseUrl;
    // Show what was actually stored (normalized, no trailing slash).
    _urlController.text = saved;
    setState(() {});

    if (saved != previous && TrackerService.isTracking) {
      // The background isolate got the old address when tracking started, so a
      // change has to stop it instead of posting to the wrong host.
      await TrackerService.stopTracking();
      if (!mounted) return;
      setState(() {});
      _showMessage('Saved $saved. Tracking stopped - start it again.');
      return;
    }
    _showMessage('Server URL saved: $saved');
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        centerTitle: true,
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The info card grows with the font scale, so let the content scroll
            // instead of overflowing on a small phone; Logout stays pinned.
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Server URL',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ServerUrlField(controller: _urlController),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Current: ${ApiService.baseUrl}',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey),
                          ),
                        ),
                        FilledButton.icon(
                          key: const Key('save-server-url'),
                          onPressed: _saveServerUrl,
                          icon: const Icon(Icons.save, size: 18),
                          label: const Text('Save'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 30),
                    const Text(
                      'Info',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                '• GPS runs in background even when screen is off'),
                            SizedBox(height: 4),
                            Text('• A notification will show while tracking'),
                            SizedBox(height: 4),
                            Text('• Location data is sent to your server'),
                            SizedBox(height: 4),
                            Text(
                                '• Switch between Tracker, Map, and Settings tabs'),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Logout button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _logout,
                icon: const Icon(Icons.logout, color: Colors.red),
                label: const Text(
                  'Logout',
                  style: TextStyle(color: Colors.red, fontSize: 16),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.red),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
