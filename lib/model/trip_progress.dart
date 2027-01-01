import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:sajilyatra/model/bus_route_model.dart';

/// Within this distance of a stop the vehicle counts as having reached it.
const arriveMetres = 80.0;

/// Where the driver is on the route: next stop, direction, trips and the
/// reported problem. GPS moves it on; the driver can also tap, and undo.
class TripProgress extends ChangeNotifier {
  TripProgress(this.route);
  final BusRoute route;

  bool forward = true;
  bool tripOn = false;
  int stop = 0; // index into [stops] of the next stop
  int trips = 0;
  String? issue; // delay or breakdown the driver reported

  ({bool forward, bool tripOn, int stop, int trips})? _before;
  LatLng? _trigger; // the stop behind the last change
  LatLng? _ignore; // just undone: not again until the vehicle leaves it

  bool get canUndo => _before != null;

  /// The stops in the direction of travel.
  List<Stop> get stops => forward ? route.stops : route.stops.reversed.toList();

  void start() {
    tripOn = true;
    stop = 0;
    _before = null;
    _ignore = null;
    notifyListeners();
  }

  /// The driver tapped "Reached this stop".
  void reached() {
    if (tripOn) _arrive(stop);
  }

  /// The driver ended the trip before the last stop.
  void end() {
    if (!tripOn) return;
    _save(stops[stop]);
    _finish();
    notifyListeners();
  }

  /// A new GPS point. Also matches a later stop, in case one was missed.
  void onPosition(LatLng p) {
    const d = Distance();
    if (_ignore != null && d(p, _ignore!) > arriveMetres) _ignore = null;
    if (!tripOn) return;
    final list = stops;
    for (var i = stop; i < list.length; i++) {
      if (list[i].position != _ignore &&
          d(p, list[i].position) <= arriveMetres) {
        return _arrive(i);
      }
    }
  }

  void undo() {
    final b = _before;
    if (b == null) return;
    forward = b.forward;
    tripOn = b.tripOn;
    stop = b.stop;
    trips = b.trips;
    _before = null;
    _ignore = _trigger;
    notifyListeners();
  }

  void report(String? problem) {
    issue = problem;
    notifyListeners();
  }

  void _arrive(int i) {
    final list = stops;
    _save(list[i]);
    if (i >= list.length - 1) {
      _finish();
    } else {
      stop = i + 1;
    }
    notifyListeners();
  }

  void _save(Stop trigger) {
    _before = (forward: forward, tripOn: tripOn, stop: stop, trips: trips);
    _trigger = trigger.position;
  }

  void _finish() {
    tripOn = false;
    trips++;
    forward = !forward; // the next trip goes back the other way
    stop = 0;
  }
}
