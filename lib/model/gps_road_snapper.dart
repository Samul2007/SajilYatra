import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const _earthRadiusMeters = 6371008.8;
const _distance = Distance();

/// Moves a GPS fix onto the nearest known road segment when it is close enough.
/// Fixes farther from the supplied road network are left unchanged.
LatLng snapToRoad(
  LatLng fix,
  Iterable<List<LatLng>> roadLines, {
  double maxDistanceMeters = 45,
}) {
  final latitudeRadians = fix.latitude * math.pi / 180;
  final longitudeScale = math.cos(latitudeRadians);
  if (longitudeScale.abs() < 0.00001) return fix;

  LatLng? nearest;
  var nearestDistance = maxDistanceMeters;
  for (final road in roadLines) {
    for (var i = 0; i < road.length - 1; i++) {
      final start = road[i];
      final end = road[i + 1];
      final startX = (start.longitude - fix.longitude) *
          math.pi /
          180 *
          longitudeScale *
          _earthRadiusMeters;
      final startY = (start.latitude - fix.latitude) *
          math.pi /
          180 *
          _earthRadiusMeters;
      final segmentX = (end.longitude - start.longitude) *
          math.pi /
          180 *
          longitudeScale *
          _earthRadiusMeters;
      final segmentY = (end.latitude - start.latitude) *
          math.pi /
          180 *
          _earthRadiusMeters;
      final segmentLengthSquared = segmentX * segmentX + segmentY * segmentY;
      if (segmentLengthSquared == 0) continue;

      final fraction = ((-(startX * segmentX + startY * segmentY)) /
              segmentLengthSquared)
          .clamp(0.0, 1.0)
          .toDouble();
      final candidate = LatLng(
        start.latitude + (end.latitude - start.latitude) * fraction,
        start.longitude + (end.longitude - start.longitude) * fraction,
      );
      final candidateDistance = _distance(fix, candidate);
      if (candidateDistance < nearestDistance) {
        nearest = candidate;
        nearestDistance = candidateDistance;
      }
    }
  }

  return nearest ?? fix;
}
