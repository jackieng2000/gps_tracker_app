import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps_tracker_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the Map tab mounts the OpenStreetMap basemap', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const MaterialApp(home: MainScreen()));
    await tester.pump();

    // The map is only built once the user opens the tab.
    expect(find.byType(FlutterMap), findsNothing);

    await tester.tap(find.byIcon(Icons.map_outlined));
    await tester.pump();

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('Live Map'), findsOneWidget);
    // Visible OSM credit is required by the tile usage policy.
    expect(find.textContaining('OpenStreetMap contributors'), findsOneWidget);

    // Dispose the map so its refresh timer and tile requests are cancelled.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
