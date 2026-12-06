import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps_tracker_app/screens/login_screen.dart';
import 'package:gps_tracker_app/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.setBaseUrl('http://127.0.0.1:8000');
  });

  testWidgets(
      'the login screen offers Google sign-in next to the password form',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    expect(find.text('Sign In'), findsOneWidget);
    expect(find.byKey(const Key('google-sign-in-button')), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets(
      'tapping Google sign-in reports a readable error instead of crashing',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    // The form scrolls on the small test viewport, so bring the button into
    // view before tapping it (a tap outside the viewport hits nothing).
    final googleButton = find.byKey(const Key('google-sign-in-button'));
    await tester.ensureVisible(googleButton);
    await tester.pumpAndSettle();

    await tester.tap(googleButton);
    // flutter_test answers every HTTP request with 400, so fetching the OAuth
    // client id from the server fails: the screen must explain that, not hang.
    await tester.pumpAndSettle();

    expect(
        find.textContaining('Google sign-in is unavailable'), findsOneWidget);
    expect(ApiService.isLoggedIn, isFalse);
  });

  test('loginWithGoogle surfaces the server error and keeps no session',
      () async {
    final error = await ApiService.loginWithGoogle('fake.id.token');

    expect(error, isNotNull);
    expect(error, contains('400'));
    expect(ApiService.isLoggedIn, isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('session_token'), isNull);
  });
}
