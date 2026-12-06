import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps_tracker_app/models/server_preset.dart';
import 'package:gps_tracker_app/screens/login_screen.dart';
import 'package:gps_tracker_app/screens/settings_screen.dart';
import 'package:gps_tracker_app/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.setBaseUrl(ApiService.defaultBaseUrl);
  });

  group('normalizeServerUrl', () {
    test('keeps a fully qualified URL as it is', () {
      expect(
        normalizeServerUrl('https://refurbish-vertical-ramrod.ngrok-free.dev'),
        'https://refurbish-vertical-ramrod.ngrok-free.dev',
      );
      expect(
        normalizeServerUrl('http://192.168.1.114:8000'),
        'http://192.168.1.114:8000',
      );
    });

    test('gives a bare LAN address plain http', () {
      expect(
        normalizeServerUrl(' 192.168.1.114:8000 '),
        'http://192.168.1.114:8000',
      );
      expect(normalizeServerUrl('localhost:8000'), 'http://localhost:8000');
    });

    test('gives a bare public host https', () {
      expect(normalizeServerUrl('example.com'), 'https://example.com');
    });

    test('drops trailing slashes', () {
      expect(
        normalizeServerUrl('http://192.168.1.114:8000/'),
        'http://192.168.1.114:8000',
      );
      expect(
        normalizeServerUrl('http://192.168.1.114:8000///'),
        'http://192.168.1.114:8000',
      );
    });

    test('rejects blank, host-less and malformed values', () {
      expect(normalizeServerUrl(''), '');
      expect(normalizeServerUrl('   '), '');
      expect(normalizeServerUrl('http://'), '');
      expect(normalizeServerUrl('http://host:not-a-port'), '');
    });
  });

  group('server presets', () {
    test('offer the home Wi-Fi server and the ngrok tunnel', () {
      expect(
        kServerPresets.map((preset) => preset.url).toList(),
        <String>[
          'http://192.168.1.114:8000',
          'https://refurbish-vertical-ramrod.ngrok-free.dev',
        ],
      );
      // A fresh install starts on one of the presets, so the matching chip is
      // highlighted without the user touching anything.
      expect(
        kServerPresets.map((preset) => preset.url),
        contains(ApiService.defaultBaseUrl),
      );
    });

    test('serverPresetFor ignores whitespace and trailing slashes', () {
      expect(serverPresetFor(' http://192.168.1.114:8000/ ')?.id, 'lan');
      expect(
        serverPresetFor('https://refurbish-vertical-ramrod.ngrok-free.dev')?.id,
        'ngrok',
      );
      expect(serverPresetFor('https://somewhere-else.example.com'), isNull);
      expect(serverPresetFor(''), isNull);
    });

    test('setBaseUrl normalizes and falls back to the default server', () {
      ApiService.setBaseUrl('192.168.1.114:8000');
      expect(ApiService.baseUrl, 'http://192.168.1.114:8000');

      ApiService.setBaseUrl('   ');
      expect(ApiService.baseUrl, ApiService.defaultBaseUrl);
    });

    test('saveBaseUrl stores the normalized URL for the next launch', () async {
      await ApiService.saveBaseUrl('192.168.1.114:8000/');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('server_url'), 'http://192.168.1.114:8000');
      expect(ApiService.baseUrl, 'http://192.168.1.114:8000');
    });
  });

  group('login screen server picker', () {
    testWidgets('shows one chip per preset and highlights the saved server',
        (WidgetTester tester) async {
      ApiService.setBaseUrl(kServerPresets.first.url);
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      expect(find.byKey(const Key('server-preset-lan')), findsOneWidget);
      expect(find.byKey(const Key('server-preset-ngrok')), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('server-preset-lan')))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('server-preset-ngrok')))
            .selected,
        isFalse,
      );
    });

    testWidgets('tapping the ngrok chip fills the URL field',
        (WidgetTester tester) async {
      ApiService.setBaseUrl(kServerPresets.first.url);
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.tap(find.byKey(const Key('server-preset-ngrok')));
      await tester.pumpAndSettle();

      final field =
          tester.widget<TextField>(find.byKey(const Key('server-url-field')));
      expect(field.controller!.text, kServerPresets.last.url);
      expect(ApiService.baseUrl, kServerPresets.last.url);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('server_url'), kServerPresets.last.url);
    });

    testWidgets('a custom URL clears both chips', (WidgetTester tester) async {
      ApiService.setBaseUrl(kServerPresets.first.url);
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.enterText(
        find.byKey(const Key('server-url-field')),
        'https://my.own.server',
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('server-preset-lan')))
            .selected,
        isFalse,
      );
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('server-preset-ngrok')))
            .selected,
        isFalse,
      );
    });

    testWidgets('an empty URL blocks the sign-in attempt',
        (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.enterText(find.byKey(const Key('server-url-field')), '   ');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Enter a server URL'), findsOneWidget);
      expect(ApiService.isLoggedIn, isFalse);
    });

    testWidgets('the picker fits a small phone without overflowing',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
      await tester.pumpAndSettle();

      // A RenderFlex overflow would surface here.
      expect(tester.takeException(), isNull);

      final lanChip =
          tester.getRect(find.byKey(const Key('server-preset-lan')));
      final ngrokChip =
          tester.getRect(find.byKey(const Key('server-preset-ngrok')));
      expect(lanChip.top, greaterThan(0));
      expect(ngrokChip.top, greaterThan(0));
      expect(ngrokChip.bottom, lessThan(640));
    });
  });

  group('settings screen server picker', () {
    testWidgets('saving a preset persists it and refreshes the shown server',
        (WidgetTester tester) async {
      ApiService.setBaseUrl(ApiService.defaultBaseUrl);
      await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));

      await tester.tap(find.byKey(const Key('server-preset-lan')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-server-url')));
      await tester.pumpAndSettle();

      const lanUrl = 'http://192.168.1.114:8000';
      expect(ApiService.baseUrl, lanUrl);
      expect(find.text('Current: $lanUrl'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('server_url'), lanUrl);

      // Let the confirmation snackbar time out so no timer outlives the test.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}
