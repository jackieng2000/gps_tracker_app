import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// OpenStreetMap (OSM) raster tile configuration for the whole app.
///
/// The map is rendered from OSM's standard raster tile service, which is free
/// to use for light traffic but has requirements
/// (https://operations.osmfoundation.org/policies/tiles/):
///
///  * an identifiable `User-Agent` - set by [OsmTileLayer] from
///    [Osm.userAgentPackageName],
///  * visible credit for the data - rendered by [OsmAttribution],
///  * no bulk downloading or pre-fetching of tiles - flutter_map only requests
///    the tiles that are on screen.
class Osm {
  const Osm._();

  /// Canonical OSM tile URL template.
  ///
  /// A single host is used on purpose: the legacy
  /// `{s}.tile.openstreetmap.org` round-robin host is discouraged by the OSM
  /// operations team, and flutter_map prints a debug warning when it is used.
  static const String tileUrlTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// OSM requires an identifiable client in the `User-Agent` header.
  ///
  /// Must stay in sync with `applicationId` in `android/app/build.gradle`
  /// (enforced by `test/osm_layers_test.dart`).
  static const String userAgentPackageName = 'com.gpstracker.gps_tracker_app';

  /// Attribution text required by OSM's ODbL licence.
  static const String attributionText = 'OpenStreetMap contributors';

  /// Copyright page shown from the attribution overlay.
  static const String copyrightUrl = 'https://www.openstreetmap.org/copyright';

  /// OSM raster tiles exist from zoom 0 to 19. The map and the tile layer are
  /// clamped to this range so no non-existent tiles are ever requested.
  static const double minZoom = 2;
  static const double maxZoom = 19;
}

/// The OpenStreetMap tile layer. Place it inside [FlutterMap.children].
class OsmTileLayer extends StatelessWidget {
  const OsmTileLayer({super.key});

  @override
  Widget build(BuildContext context) {
    return TileLayer(
      urlTemplate: Osm.tileUrlTemplate,
      userAgentPackageName: Osm.userAgentPackageName,
      minZoom: Osm.minZoom,
      maxZoom: Osm.maxZoom,
      maxNativeZoom: Osm.maxZoom.toInt(),
      // Keep the tiles of the previous zoom level while panning/zooming so the
      // map does not flash empty, and drop tiles that failed to load once they
      // leave the viewport so they get retried on the next visit.
      keepBuffer: 2,
      panBuffer: 1,
      evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
    );
  }
}

/// Always-visible "© OpenStreetMap contributors" credit.
///
/// OSM's tile usage policy requires the credit to be visible whenever the map
/// is shown, so a permanently visible overlay is used instead of a collapsed
/// attribution button. Tapping it opens the copyright notice.
class OsmAttribution extends StatelessWidget {
  const OsmAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    return SimpleAttributionWidget(
      alignment: Alignment.bottomLeft,
      backgroundColor: Colors.white.withValues(alpha: 0.85),
      source: const Text(
        Osm.attributionText,
        style: TextStyle(fontSize: 10, color: Colors.black87),
      ),
      onTap: () => showOsmCopyright(context),
    );
  }
}

/// Shows the OSM copyright notice (ODbL) with the licence URL.
Future<void> showOsmCopyright(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: const Row(
        children: [
          Icon(Icons.copyright, color: Colors.deepPurple),
          SizedBox(width: 8),
          Expanded(child: Text('Map data')),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text(
            'Map tiles and data are © OpenStreetMap contributors, made '
            'available under the Open Database Licence (ODbL).',
          ),
          SizedBox(height: 10),
          SelectableText(
            Osm.copyrightUrl,
            style: TextStyle(fontSize: 12, color: Colors.deepPurple),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
