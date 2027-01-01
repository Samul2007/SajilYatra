import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:sajilyatra/model/route_gap.dart';
import 'package:sajilyatra/model/seat_status_model.dart';
import 'package:sajilyatra/model/shift_model.dart';

/// Who is on a vehicle right now.
class Crew {
  final String? driver;
  final String? conductor;
  final String? issue; // 'Heavy traffic', 'Road blocked', 'Breakdown'...
  final SeatStatus? seat; // the conductor's report
  final DateTime? seatAt;
  final String? nextStop; // null = the driver is not on a trip
  final int? trips; // trips the driver has finished
  const Crew({
    this.driver,
    this.conductor,
    this.issue,
    this.seat,
    this.seatAt,
    this.nextStop,
    this.trips,
  });
}

/// Shares a vehicle's shift with the other phones: the driver and conductor
/// pair up on the same vehicle, and seat status and problems reach everyone.
/// Firestore document `vehicle_shifts/{plate}`.
abstract class StaffSyncRepo {
  Future<void> join(Shift shift, String role, String name);
  Future<void> leave(Shift shift, String role);
  Future<void> setSeat(Shift shift, SeatStatus status);
  Future<void> setIssue(Shift shift, String? issue);
  Future<void> setProgress(Shift shift, String? nextStop, int trips);

  /// The driver's position, for the gap between vehicles; null removes it.
  Future<void> setPosition(Shift shift, LatLng? position, bool forward);
  Stream<Crew> watchCrew(Shift shift);

  /// The other vehicles on this route that have a driver and a position.
  Stream<List<OtherVehicle>> watchOthers(Shift shift);

  /// Firestore when Firebase started, else one that shares nothing.
  static StaffSyncRepo current() =>
      Firebase.apps.isNotEmpty ? FirestoreStaffSyncRepo() : NoStaffSyncRepo();
}

class NoStaffSyncRepo implements StaffSyncRepo {
  @override
  Future<void> join(Shift shift, String role, String name) async {}
  @override
  Future<void> leave(Shift shift, String role) async {}
  @override
  Future<void> setSeat(Shift shift, SeatStatus status) async {}
  @override
  Future<void> setIssue(Shift shift, String? issue) async {}
  @override
  Future<void> setProgress(Shift shift, String? nextStop, int trips) async {}
  @override
  Future<void> setPosition(Shift shift, LatLng? position, bool forward) async {}
  @override
  Stream<Crew> watchCrew(Shift shift) => const Stream.empty();
  @override
  Stream<List<OtherVehicle>> watchOthers(Shift shift) => const Stream.empty();
}

class FirestoreStaffSyncRepo implements StaffSyncRepo {
  static const _wait = Duration(seconds: 6);
  final _docs = FirebaseFirestore.instance.collection('vehicle_shifts');

  String _id(Shift s) => s.vehicle.plate.replaceAll(' ', '_');

  DocumentReference<Map<String, dynamic>> _doc(Shift s) => _docs.doc(_id(s));

  String _route(Shift s) => '${s.route.from} - ${s.route.to}';

  /// The fields each role writes, cleared when it joins or leaves so nothing
  /// from an earlier shift is shown.
  Map<String, Object> _cleared(String role) => {
    for (final f
        in role == 'Driver'
            ? const [
                'nextStop',
                'trips',
                'issue',
                'issueAt',
                'lat',
                'lng',
                'posAt',
                'forward',
              ]
            : const ['seat', 'seatAt'])
      f: FieldValue.delete(),
  };

  Future<void> _run(String what, Future<void> Function() job) async {
    try {
      await job().timeout(_wait);
    } catch (e) {
      debugPrint('Could not $what in Firestore: $e');
    }
  }

  String _field(String role) => role.toLowerCase(); // 'driver' / 'conductor'

  @override
  Future<void> join(Shift shift, String role, String name) => _run(
    'join the shift',
    () => _doc(shift).set({
      ..._cleared(role),
      _field(role): name,
      'route': _route(shift),
      'vehicle': shift.vehicle.name,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)),
  );

  @override
  Future<void> leave(Shift shift, String role) => _run(
    'leave the shift',
    () => _doc(shift).set({
      ..._cleared(role),
      _field(role): FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)),
  );

  @override
  Future<void> setSeat(Shift shift, SeatStatus status) => _run(
    'save the seat status',
    () => _doc(shift).set({
      'seat': status.name,
      'seatAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)),
  );

  @override
  Future<void> setIssue(Shift shift, String? issue) => _run(
    'save the problem report',
    () => _doc(shift).set({
      'issue': issue ?? FieldValue.delete(),
      'issueAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)),
  );

  @override
  Future<void> setProgress(Shift shift, String? nextStop, int trips) => _run(
    'save the next stop',
    () => _doc(shift).set({
      'nextStop': nextStop ?? FieldValue.delete(),
      'trips': trips,
    }, SetOptions(merge: true)),
  );

  @override
  Future<void> setPosition(Shift shift, LatLng? position, bool forward) => _run(
    'save the position',
    () => _doc(shift).set({
      'lat': position?.latitude ?? FieldValue.delete(),
      'lng': position?.longitude ?? FieldValue.delete(),
      'forward': forward,
      'posAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)),
  );

  // A time still on its way to the server reads as null: it is from just now.
  DateTime _time(Object? value) =>
      value is Timestamp ? value.toDate() : DateTime.now();

  @override
  Stream<Crew> watchCrew(Shift shift) => _doc(shift).snapshots().map((d) {
    final m = d.data();
    final seat = SeatStatus.values.asNameMap()[m?['seat']];
    return Crew(
      driver: m?['driver'] as String?,
      conductor: m?['conductor'] as String?,
      issue: m?['issue'] as String?,
      seat: seat,
      seatAt: seat == null ? null : _time(m?['seatAt']),
      nextStop: m?['nextStop'] as String?,
      trips: (m?['trips'] as num?)?.toInt(),
    );
  });

  @override
  Stream<List<OtherVehicle>> watchOthers(Shift shift) => _docs
      .where('route', isEqualTo: _route(shift))
      .snapshots()
      .map(
        (q) => [
          for (final d in q.docs)
            if (d.id != _id(shift) &&
                d.data()['driver'] != null &&
                d.data()['lat'] is num &&
                d.data()['lng'] is num)
              OtherVehicle(
                d.data()['vehicle'] as String? ?? d.id,
                LatLng(
                  (d.data()['lat'] as num).toDouble(),
                  (d.data()['lng'] as num).toDouble(),
                ),
                d.data()['forward'] != false,
                _time(d.data()['posAt']),
              ),
        ],
      );
}
