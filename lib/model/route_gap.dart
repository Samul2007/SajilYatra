import 'dart:math';

import 'package:latlong2/latlong.dart';

/// Another vehicle on the same route, as its driver's phone last sent it.
class OtherVehicle {
  final String name;
  final LatLng position;
  final bool forward; // direction of travel along the route
  final DateTime at;
  const OtherVehicle(this.name, this.position, this.forward, this.at);
}

/// A position older than this is not used.
const positionFresh = Duration(minutes: 2);

/// How far along [line] the point nearest to [p] is, in metres.
double alongMetres(LatLng p, List<LatLng> line) {
  const perLat = 111320.0;
  final perLng = perLat * cos(p.latitude * pi / 180);
  var best = double.infinity;
  var along = 0.0, walked = 0.0;
  for (var i = 0; i < line.length - 1; i++) {
    final a = line[i], b = line[i + 1];
    final ax = (a.longitude - p.longitude) * perLng;
    final ay = (a.latitude - p.latitude) * perLat;
    final dx = (b.longitude - a.longitude) * perLng;
    final dy = (b.latitude - a.latitude) * perLat;
    final length = dx * dx + dy * dy;
    final t =
        length == 0 ? 0.0 : (-(ax * dx + ay * dy) / length).clamp(0.0, 1.0);
    final x = ax + dx * t, y = ay + dy * t;
    final d = x * x + y * y;
    if (d < best) {
      best = d;
      along = walked + sqrt(length) * t;
    }
    walked += sqrt(length);
  }
  return along;
}

/// The nearest vehicle ahead going the same way, or null if there is none.
/// [road] is the route in its forward direction.
({String name, double metres})? vehicleAhead(
  LatLng me,
  bool forward,
  List<LatLng> road,
  List<OtherVehicle> others,
  DateTime now,
) {
  final line = forward ? road : road.reversed.toList();
  final mine = alongMetres(me, line);
  ({String name, double metres})? nearest;
  for (final o in others) {
    if (o.forward != forward || now.difference(o.at) > positionFresh) continue;
    final gap = alongMetres(o.position, line) - mine;
    if (gap >= 0 && (nearest == null || gap < nearest.metres)) {
      nearest = (name: o.name, metres: gap);
    }
  }
  return nearest;
}
