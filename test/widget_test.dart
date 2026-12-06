import 'package:flutter_test/flutter_test.dart';
import 'package:gps_tracker_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('App shows the login screen when no session is stored',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const GpsTrackerApp());
    // AppEntry resolves the stored session asynchronously before it decides
    // between the login screen and the tracker shell.
    await tester.pumpAndSettle();

    expect(find.text('GPS Tracker'), findsOneWidget);
  });
}
