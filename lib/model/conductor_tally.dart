import 'package:flutter/foundation.dart';

/// What the conductor has counted during one shift.
class ConductorTally extends ChangeNotifier {
  int onBoard = 0;
  int passengers = 0; // passengers who paid
  int cash = 0; // rupees to hand over
  int trips = 0; // trips the driver finished while we were paired
  bool sawDriver = false;
  int? _driverTrips;
  ({int people, int amount})? _last;

  bool get canUndo => _last != null;
  ({int people, int amount})? get last => _last;

  void board(int change) {
    final next = onBoard + change;
    if (next < 0) return;
    onBoard = next;
    notifyListeners();
  }

  void collect(int people, int amount) {
    if (people <= 0) return;
    passengers += people;
    cash += amount;
    _last = (people: people, amount: amount);
    notifyListeners();
  }

  void undo() {
    final l = _last;
    if (l == null) return;
    passengers -= l.people;
    cash -= l.amount;
    _last = null;
    notifyListeners();
  }

  /// The driver's trip count, or null while no driver is on the vehicle. Only
  /// changes seen after the first reading count.
  void sawDriverTrips(int? count) {
    if (count == null) {
      _driverTrips = null;
      return;
    }
    final previous = _driverTrips;
    _driverTrips = count;
    if (sawDriver && previous == count) return;
    sawDriver = true;
    if (previous != null) {
      trips += count - previous;
      if (trips < 0) trips = 0;
    }
    notifyListeners();
  }
}
