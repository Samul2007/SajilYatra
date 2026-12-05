import 'dart:async';
import 'dart:math';

import 'package:sajilyatra/model/bus_route.dart';
import 'package:sajilyatra/model/trip_share.dart';

/// Where a shared trip lives, so a family member can follow it (US 2.3).
///
/// [LocalTripShareRepository] keeps everything on this phone: enough to try
/// the whole flow, but no browser can open its link. To make the link work
/// for real, write a `FirebaseTripShareRepository` with the same four methods
/// and pass it to TripShareService (nothing else in the app changes):
///   * start  -> create Firestore document `trips/{token}` with the route,
///               vehicle, startedAt, expiresAt and active=true; return a
///               [TripShare] whose liveLink is `https://YOUR-PROJECT.web.app/t/` plus the token
///   * update -> write position, etaMinutes, nextStop, updatedAt to that document
///   * stop   -> set active=false (the web page then says "trip ended")
///   * watch  -> listen to the document (the web page does the same in JavaScript)
/// Rules: anyone may `get` one trip by its token but not `list` trips; only
/// the signed-in owner may create, update or stop their own trip.
abstract class TripShareRepository {
  Future<TripShare> start({required BusRoute route, required DateTime now, required Duration validFor});
  Future<void> update(String token, TripSnapshot snapshot);
  Future<void> stop(String token);

  /// What a follower sees: the latest snapshot at once, then each update.
  Stream<TripSnapshot> watch(String token);
}

class LocalTripShareRepository implements TripShareRepository {
  LocalTripShareRepository({Random? random}) : _random = random ?? Random.secure();

  final Random _random;
  final _latest = <String, TripSnapshot>{};
  final _controllers = <String, StreamController<TripSnapshot>>{};

  @override
  Future<TripShare> start({
    required BusRoute route,
    required DateTime now,
    required Duration validFor,
  }) async {
    final token = newTripToken(_random);
    _controllers[token] = StreamController<TripSnapshot>.broadcast();
    return TripShare(
      token: token,
      routeName: '${route.from} → ${route.to}',
      vehicleName: route.vehicleName,
      plate: route.plate,
      startedAt: now,
      expiresAt: now.add(validFor),
      liveLink: null, // no server yet, so there is no real link
    );
  }

  @override
  Future<void> update(String token, TripSnapshot snapshot) async {
    _latest[token] = snapshot;
    _controllers[token]?.add(snapshot);
  }

  @override
  Future<void> stop(String token) async {
    final last = _latest[token];
    final ended = TripSnapshot(
      position: last?.position,
      etaMinutes: last?.etaMinutes,
      nextStop: last?.nextStop ?? '',
      updatedAt: DateTime.now(),
      active: false,
    );
    _latest[token] = ended;
    _controllers[token]?.add(ended);
  }

  @override
  Stream<TripSnapshot> watch(String token) async* {
    final controller = _controllers[token];
    if (controller == null) return;
    final last = _latest[token];
    if (last != null) yield last;
    yield* controller.stream;
  }
}
