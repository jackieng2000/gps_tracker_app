import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps_tracker_app/main.dart';

void main() {
  testWidgets('App renders tracker screen', (WidgetTester tester) async {
    await tester.pumpWidget(const GpsTrackerApp());
    expect(find.text('GPS Tracker'), findsOneWidget);
  });
}
