import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/model/conductor_tally.dart';
import 'package:sajilyatra/model/route_gap.dart';
import 'package:sajilyatra/model/seat_status_model.dart';
import 'package:sajilyatra/model/shift_model.dart';
import 'package:sajilyatra/model/shift_record_model.dart';
import 'package:sajilyatra/model/trip_progress.dart';
import 'package:sajilyatra/repository/shift_repo.dart';
import 'package:sajilyatra/repository/staff_sync_repo.dart';
import 'package:sajilyatra/view/shift/partner_status.dart';
import 'package:sajilyatra/view/staff/conductor_dashboard.dart';
import 'package:sajilyatra/view/staff/driver_dashboard.dart';
import 'package:sajilyatra/viewmodel/shift_view_model.dart';

class _Gps implements ShiftRepository {
  final controller = StreamController<BroadcastPoint>.broadcast();
  @override
  Future<String?> prepare() async => null;
  @override
  Stream<BroadcastPoint> watchPoints() => controller.stream;
  @override
  void broadcast(Shift shift, BroadcastPoint point) {}
}

void main() {
  const route = BusRoute.kalankiKoteshwor;
  LatLng at(int i) => route.stops[i].position;
  const away = LatLng(27.75, 85.25);

  test('every stop is close enough to its road to be detected', () {
    for (final r in BusRoute.all) {
      final road = r.roadLine;
      for (final s in r.stops) {
        final nearest = [
          for (final p in road) const Distance()(p, s.position),
        ].reduce((a, b) => a < b ? a : b);
        expect(nearest, lessThan(arriveMetres), reason: '${r.from} ${s.name}');
      }
    }
  });

  test('driving the whole road moves one stop at a time, ending once', () {
    for (final r in BusRoute.all) {
      for (final forward in [true, false]) {
        final road = forward ? r.roadLine : r.roadLine.reversed.toList();
        final t = TripProgress(r)
          ..forward = forward
          ..start();
        final names = [for (final s in t.stops) s.name];
        final seen = [names.first];
        for (var i = 0; i < road.length - 1; i++) {
          final a = road[i], b = road[i + 1];
          final n = (const Distance()(a, b) / 20).ceil() + 1;
          for (var k = 0; k <= n; k++) {
            t.onPosition(
              LatLng(
                a.latitude + (b.latitude - a.latitude) * k / n,
                a.longitude + (b.longitude - a.longitude) * k / n,
              ),
            );
            final next = t.tripOn ? t.stops[t.stop].name : 'end';
            if (seen.last != next) seen.add(next);
          }
        }
        expect(seen, [...names, 'end'], reason: '${r.vehicleName} $forward');
        expect(t.trips, 1);
      }
    }
  });

  test('the driver sees how full the conductor says it is, and how old', () {
    final now = DateTime(2026, 1, 1, 10);
    String line(Crew? c) => partnerStatus(c, driving: true, now: now).text;
    Crew report(int minutes) => Crew(
      conductor: 'Sita',
      seat: SeatStatus.packed,
      seatAt: now.subtract(Duration(minutes: minutes)),
    );
    expect(line(null), 'No conductor on this vehicle yet');
    expect(line(report(0)), 'Conductor: Packed, just now');
    expect(line(report(2)), 'Conductor: Packed, 2 min ago');
    expect(line(report(25)), 'Conductor on board: Sita'); // too old to trust
  });

  group('automatic stops', () {
    test('GPS moves to the next stop, also past a missed one', () {
      final t = TripProgress(route)..start();
      t.onPosition(away);
      expect(t.stop, 0);
      t.onPosition(at(0));
      expect(t.stop, 1);
      t.onPosition(at(3)); // stops 1 and 2 were missed
      expect(t.stop, 4);
    });

    test('undo is not redone until the vehicle leaves the stop', () {
      final t = TripProgress(route)..start();
      t.onPosition(at(1));
      t.undo();
      expect(t.stop, 0);
      t.onPosition(at(1)); // still standing there
      expect(t.stop, 0);
      t.onPosition(away);
      t.onPosition(at(1));
      expect(t.stop, 2);
    });

    test('undo at the last stop restores trip, count and direction', () {
      final t = TripProgress(route)..start();
      t.onPosition(at(route.stops.length - 1));
      expect((t.tripOn, t.trips, t.forward), (false, 1, false));
      t.undo();
      expect((t.tripOn, t.trips, t.forward, t.stop), (true, 0, true, 0));
    });
  });

  test('gap counts only the same direction, ahead and recent', () {
    final road = route.roadLine;
    final now = DateTime(2026, 1, 1, 10);
    OtherVehicle other(String n, int stop, {bool forward = true, int age = 0}) =>
        OtherVehicle(
          n,
          at(stop),
          forward,
          now.subtract(Duration(minutes: age)),
        );
    final found = vehicleAhead(at(2), true, road, [
      other('behind', 0),
      other('other way', 3, forward: false),
      other('old', 3, age: 5),
      other('far', 6),
      other('near', 4),
    ], now);
    expect(found!.name, 'near');
    expect(found.metres, greaterThan(500));
    // Going the other way, "ahead" is towards Kalanki.
    expect(
      vehicleAhead(at(4), false, road, [
        other('back', 2, forward: false),
      ], now)!.name,
      'back',
    );
    expect(vehicleAhead(at(4), true, road, [other('x', 2)], now), isNull);
  });

  test('seat suggestion follows the seats', () {
    expect(suggestSeat(13, 14), SeatStatus.empty);
    expect(suggestSeat(14, 14), SeatStatus.standing);
    expect(suggestSeat(20, 14), SeatStatus.packed);
  });

  test('tally counts cash, undo, and only trips seen while paired', () {
    final t = ConductorTally()
      ..collect(2, 48)
      ..collect(1, 12);
    t.undo();
    expect((t.passengers, t.cash), (2, 48));
    t.sawDriverTrips(3); // the driver had done 3 before
    expect(t.trips, 0);
    t.sawDriverTrips(5);
    expect(t.trips, 2);
    t.sawDriverTrips(null); // driver left
    t.sawDriverTrips(0);
    t.sawDriverTrips(1);
    expect(t.trips, 3);
  });

  test('shift history saved before these totals still loads', () {
    final r = ShiftRecord.fromJson({
      'vehicleName': 'Micro 12',
      'plate': 'Ba 2 Kha 4471',
      'from': 'Kalanki',
      'to': 'Koteshwor',
      'role': 'Driver',
      'startedAt': '2026-01-01T08:00:00.000',
      'endedAt': '2026-01-01T12:00:00.000',
    });
    expect((r.trips, r.cash), (null, null));
  });

  test('break is due after four hours, only while stopped', () async {
    var now = DateTime(2026, 1, 1, 8);
    final gps = _Gps();
    final vm = ShiftViewModel(repository: gps, clock: () => now);
    await vm.start();
    Future<void> move(double speed) async {
      gps.controller.add(BroadcastPoint(away, speed, now));
      await Future<void>.delayed(Duration.zero);
    }

    now = now.add(breakAfter);
    await move(30);
    expect(vm.breakDue, isFalse); // moving
    now = now.add(const Duration(minutes: 1)); // no new points: stopped
    expect(vm.breakDue, isTrue);
    vm.tookBreak();
    expect(vm.breakDue, isFalse);
    await vm.end();
  });

  testWidgets('conductor discounts each passenger and tallies cash', (t) async {
    final tally = ConductorTally();
    final shift = Shift(route, Vehicle.all.first, DateTime.now());
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ConductorDashboard(
              shift: shift,
              sync: NoStaffSyncRepo(),
              tally: tally,
            ),
          ),
        ),
      ),
    );
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pump();
    }

    String total() =>
        t.widget<Text>(find.byKey(const Key('conductorTotal'))).data!;
    int rupees() => int.parse(RegExp(r'\d+').firstMatch(total())!.group(0)!);
    final full = rupees();
    await tap(find.byKey(const Key('more-student')));
    expect(total(), contains('2 passenger'));
    expect(rupees(), full + (full * 0.55).round());

    final due = rupees();
    await tap(find.text('Fare collected'));
    expect((tally.cash, tally.passengers), (due, 2));
    expect(total(), contains('1 passenger')); // ready for the next one
    await tap(find.text('Undo'));
    expect(tally.cash, 0);

    await tap(find.byKey(const Key('more-onBoard')));
    expect(tally.onBoard, 1);
    expect(find.textContaining('Suggested: Empty'), findsOneWidget);
  });

  testWidgets('driver card shows Undo after reaching a stop', (t) async {
    final shift = Shift(route, Vehicle.all.first, DateTime.now());
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DriverDashboard(shift: shift, sync: NoStaffSyncRepo()),
          ),
        ),
      ),
    );
    await t.tap(find.text('Start trip'));
    await t.pump();
    expect(find.text('Undo'), findsNothing);
    await t.tap(find.text('Reached this stop'));
    await t.pump();
    expect(find.text('Kalimati'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(find.text('Kalimati'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
