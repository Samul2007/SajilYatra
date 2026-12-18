import 'dart:math' as math;

/// Where the map tiles come from. One place, so the live map and the download
/// use the same server.
/// shortcut: the public OpenStreetMap server is fine for a demo and for one
/// download of this size, but its rules forbid heavy use. Before launch, point
/// this at a tile server the project controls (or a paid provider).
const tileUrlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const tileUserAgent = 'com.example.sajilyatra.sajilyatra';

/// One map tile: zoom level and column/row in that zoom's grid.
class TileId {
  final int z, x, y;
  const TileId(this.z, this.x, this.y);

  @override
  bool operator ==(Object other) =>
      other is TileId && other.z == z && other.x == x && other.y == y;
  @override
  int get hashCode => Object.hash(z, x, y);
  @override
  String toString() => '$z/$x/$y';

  String url([String template = tileUrlTemplate]) =>
      template.replaceAll('{z}', '$z').replaceAll('{x}', '$x').replaceAll('{y}', '$y');
}

/// A rectangle of the map and the zoom levels to keep (US 6.1).
class MapArea {
  final String name;
  final double south, west, north, east;
  final int minZoom, maxZoom;
  const MapArea({
    required this.name,
    required this.south,
    required this.west,
    required this.north,
    required this.east,
    required this.minZoom,
    required this.maxZoom,
  });

  /// Kathmandu, Lalitpur and Bhaktapur. Zoom 12 shows the whole valley, 15 shows
  /// individual streets and stops.
  static const kathmanduValley = MapArea(
    name: 'Kathmandu Valley',
    south: 27.58,
    west: 85.20,
    north: 27.80,
    east: 85.55,
    minZoom: 12,
    maxZoom: 15,
  );

  static int _tileX(double lon, int z) =>
      ((lon + 180) / 360 * (1 << z)).floor();

  static int _tileY(double lat, int z) {
    final r = lat * math.pi / 180;
    return ((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) /
            2 *
            (1 << z))
        .floor();
  }

  /// Every tile that covers the area, zoom by zoom.
  List<TileId> get tiles {
    final out = <TileId>[];
    for (var z = minZoom; z <= maxZoom; z++) {
      final x0 = _tileX(west, z), x1 = _tileX(east, z);
      final y0 = _tileY(north, z), y1 = _tileY(south, z); // north has the smaller y
      for (var x = x0; x <= x1; x++) {
        for (var y = y0; y <= y1; y++) {
          out.add(TileId(z, x, y));
        }
      }
    }
    return out;
  }

  int get tileCount => tiles.length;

  /// Rough size before downloading. A map tile averages about 15 KB.
  int get estimatedBytes => tileCount * 15 * 1024;
}

/// A downloaded map package on the phone.
class OfflinePackage {
  final String areaName;
  final DateTime downloadedAt;
  final int tileCount;
  final int bytes;
  const OfflinePackage({
    required this.areaName,
    required this.downloadedAt,
    required this.tileCount,
    required this.bytes,
  });

  Map<String, dynamic> toJson() => {
        'areaName': areaName,
        'downloadedAt': downloadedAt.toIso8601String(),
        'tileCount': tileCount,
        'bytes': bytes,
      };

  factory OfflinePackage.fromJson(Map<String, dynamic> m) => OfflinePackage(
        areaName: m['areaName'] as String,
        downloadedAt: DateTime.parse(m['downloadedAt'] as String),
        tileCount: m['tileCount'] as int,
        bytes: m['bytes'] as int,
      );
}

/// "850 KB", "12.4 MB".
String formatBytes(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
