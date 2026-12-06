import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gps_tracker_app/widgets/osm_layers.dart';

/// The whole app renders its basemap from OpenStreetMap. These tests pin the
/// configuration that OSM's tile usage policy depends on, so that a future
/// edit cannot silently break it.
void main() {
  group('Osm tile configuration', () {
    test('requests tiles from the canonical HTTPS endpoint', () {
      final uri = Uri.parse(Osm.tileUrlTemplate
          .replaceAll('{z}', '12')
          .replaceAll('{x}', '2048')
          .replaceAll('{y}', '1361'));

      expect(uri.scheme, 'https');
      expect(uri.host, 'tile.openstreetmap.org');
      expect(uri.path, '/12/2048/1361.png');
    });

    test('avoids the deprecated {s} subdomain round-robin', () {
      // OSM's operations team discourages the a/b/c subdomains (and
      // flutter_map prints a debug warning when they are used).
      expect(Osm.tileUrlTemplate, isNot(contains('{s}')));
      for (final placeholder in ['{z}', '{x}', '{y}']) {
        expect(Osm.tileUrlTemplate, contains(placeholder));
      }
    });

    test('clamps the map to the zoom levels OSM actually serves', () {
      expect(Osm.minZoom, greaterThanOrEqualTo(0));
      expect(Osm.maxZoom, 19);
      expect(Osm.minZoom, lessThan(Osm.maxZoom));
    });

    test('sends an identifiable User-Agent (the Android applicationId)', () {
      final gradle = File('android/app/build.gradle');
      expect(gradle.existsSync(), isTrue,
          reason: 'test must be run from the Flutter package root');

      final match = RegExp(r'applicationId\s*=\s*"([^"]+)"')
          .firstMatch(gradle.readAsStringSync());
      expect(match, isNotNull,
          reason: 'applicationId not found in gradle file');
      expect(Osm.userAgentPackageName, match!.group(1));
    });

    test('points at the OSM copyright page', () {
      expect(Osm.attributionText, contains('OpenStreetMap'));
      expect(Uri.parse(Osm.copyrightUrl).host, 'www.openstreetmap.org');
    });
  });

  group('OsmAttribution', () {
    testWidgets('shows a permanently visible OpenStreetMap credit',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: OsmAttribution())),
      );

      expect(find.textContaining('OpenStreetMap contributors'), findsOneWidget);
    });

    testWidgets('opens the ODbL copyright notice when tapped', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: OsmAttribution())),
      );

      await tester.tap(find.textContaining('OpenStreetMap contributors'));
      await tester.pumpAndSettle();

      expect(find.text('Map data'), findsOneWidget);
      expect(find.textContaining(Osm.copyrightUrl), findsOneWidget);
    });
  });
}
