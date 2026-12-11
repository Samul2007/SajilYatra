import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/model/trip_share_model.dart';
import 'package:sajilyatra/model/vehicle_status_model.dart';
import 'package:sajilyatra/repository/sos_service.dart';
import 'package:sajilyatra/repository/trip_share_repo.dart';
import 'package:sajilyatra/repository/trip_share_repo_impl.dart';

/// Track My Ride (US 2.3): the vehicle the user boarded, and the trip they
/// share with family. While sharing, the vehicle's position and ETA are
/// pushed to the repository every few seconds; sharing ends when the user
/// stops it, leaves the ride, or the link expires.
class TripShareService extends ChangeNotifier {
  TripShareService({
    TripShareRepository? repository,
    DateTime Function()? clock,
    this.pushEvery = const Duration(seconds: 5),
    this.validFor = const Duration(hours: 4),
  })  : repository = repository ?? LocalTripShareRepository(),
        _now = clock ?? DateTime.now;

  static final instance = TripShareService();

  final TripShareRepository repository;
  final DateTime Function() _now;
  final Duration pushEvery;
  final Duration validFor; // the link stops working after this

  BusRoute? boarded; // the ride the user is on
  TripShare? share; // non-null while sharing
  VehicleStatus? _latest;
  DateTime? _lastPush;

  bool get isSharing => share != null;

  /// The user got on [route]. (Sharing a different ride first ends the old one.)
  void board(BusRoute route) {
    if (boarded != route) stopSharing();
    boarded = route;
    notifyListeners();
  }

  /// The user got off: the ride and any sharing end.
  Future<void> leave() async {
    await stopSharing();
    boarded = null;
    notifyListeners();
  }

  Future<void> startSharing() async {
    final route = boarded;
    if (route == null || share != null) return;
    share = await repository.start(route: route, now: _now(), validFor: validFor);
    _lastPush = null;
    notifyListeners();
    await _push(); // the first position goes out at once
  }

  Future<void> stopSharing() async {
    final s = share;
    if (s == null) return;
    share = null;
    _lastPush = null;
    notifyListeners();
    await repository.stop(s.token);
  }

  /// The live map reports each new position of [route] here.
  void onStatus(BusRoute route, VehicleStatus status) {
    if (route != boarded) return;
    _latest = status;
    final s = share;
    if (s == null) return;
    if (!_now().isBefore(s.expiresAt)) {
      stopSharing(); // the link has expired
      return;
    }
    final last = _lastPush;
    if (last == null || _now().difference(last) >= pushEvery) _push();
  }

  Future<void> _push() async {
    final s = share, v = _latest;
    if (s == null || v == null) return;
    _lastPush = _now();
    await repository.update(
      s.token,
      TripSnapshot(
        position: v.position,
        etaMinutes: v.etaMinutes,
        nextStop: v.nextStop.name,
        updatedAt: _now(),
        active: true,
      ),
    );
  }

  /// The message for family. With a real live link it points there; without
  /// one it holds a map link for the position right now. Shared through the
  /// phone's share menu, so the user picks who gets it.
  String shareText() {
    final s = share;
    if (s == null) return '';
    final v = _latest;
    final stop = v == null ? '' : trNow(v.nextStop.name);
    final eta = v?.etaMinutes;
    final place = s.liveLink ?? (v == null ? '' : mapLink(v.position));
    final text = trNow(
      s.liveLink != null
          ? 'I am riding {} ({}) from {}. Follow my ride live: {}'
          : 'I am riding {} ({}) from {}. My position now: {}',
      [trNow(s.vehicleName), trNow(s.plate), _routeText(s), '{LINK}'],
    ).replaceFirst('{LINK}', place);
    if (v == null || stop.isEmpty) return text;
    return '$text\n${trNow('Next stop: {}, about {} min', [stop, eta ?? 0])}';
  }

  String _routeText(TripShare s) =>
      s.routeName.split(' → ').map(trNow).join(' → ');

  /// Opens the phone's share menu with [shareText].
  Future<void> shareLink() => SharePlus.instance.share(
      ShareParams(text: shareText(), subject: 'Track my ride'));
}
