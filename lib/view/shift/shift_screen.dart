import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/constants/app_colors.dart';
import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/model/route_gap.dart';
import 'package:sajilyatra/model/shift_model.dart';
import 'package:sajilyatra/model/shift_record_model.dart';
import 'package:sajilyatra/repository/shift_history_store.dart';
import 'package:sajilyatra/repository/profile_store.dart';
import 'package:sajilyatra/view/profile/id_verification_screen.dart';
import 'package:sajilyatra/viewmodel/shift_view_model.dart';
import 'package:sajilyatra/view/shift/partner_status.dart';
import 'package:sajilyatra/repository/staff_sync_repo.dart';
import 'package:sajilyatra/repository/account_store.dart';
import 'package:sajilyatra/view/staff/conductor_dashboard.dart';
import 'package:sajilyatra/view/staff/driver_dashboard.dart';
import 'package:sajilyatra/view/safety/sos_button.dart';

class ShiftScreen extends StatefulWidget {
  const ShiftScreen({super.key});

  @override
  State<ShiftScreen> createState() => _ShiftScreenState();
}

class _ShiftScreenState extends State<ShiftScreen> {
  var _vm = ShiftViewModel(
    isVerified: ProfileStore.instance.isVerifiedConductor,
  );
  final _sync = StaffSyncRepo.current();
  Shift? _joined; // the shift this phone has told the others about
  StreamSubscription<Crew>? _crewSub;
  StreamSubscription<List<OtherVehicle>>? _othersSub;
  Crew? _crew;
  List<OtherVehicle>? _others; // null until the server has answered
  bool _othersFailed = false;
  Timer? _tick; // keeps "2 min ago" and the gap current
  String? _sentProgress;
  LatLng? _sentPosition;
  DateTime? _sentAt;

  String get _role => ProfileStore.instance.staffRole ?? 'Driver';

  @override
  void initState() {
    super.initState();
    _vm.addListener(_shareShift);
    _tick = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted || !_vm.isActive) return;
      _publish();
      setState(() {});
    });
  }

  /// Tells the server when this phone starts or ends a shift, so the driver and
  /// conductor of one vehicle can see each other.
  void _shareShift() {
    final s = _vm.shift;
    if (s != null && _joined == null) {
      _joined = s;
      _sync.join(s, _role, AccountStore.instance.name ?? _role);
      _crewSub = _sync.watchCrew(s).listen(_onCrew, onError: (_) {});
      if (_role == 'Driver') {
        _othersSub = _sync.watchOthers(s).listen(
          (v) {
            if (mounted) setState(() => _others = v);
          },
          onError: (Object e) {
            debugPrint('Could not read the other vehicles: $e');
            if (mounted) setState(() => _othersFailed = true);
          },
        );
      }
    } else if (s == null && _joined != null) {
      _sync.leave(_joined!, _role);
      _stopWatching();
    }
    _publish();
  }

  void _stopWatching() {
    _crewSub?.cancel();
    _othersSub?.cancel();
    _joined = null;
    _crew = null;
    _others = null;
    _othersFailed = false;
    _sentProgress = null;
    _sentPosition = null;
    _sentAt = null;
  }

  void _onCrew(Crew crew) {
    if (!mounted) return;
    setState(() => _crew = crew);
    if (_role != 'Driver') {
      _vm.tally?.sawDriverTrips(
        crew.driver == null ? null : crew.trips ?? 0,
      );
    }
  }

  /// The driver's next stop, and position while on a trip.
  void _publish() {
    final s = _vm.shift, trip = _vm.trip;
    if (s == null || trip == null || _role != 'Driver') return;
    final next = trip.tripOn ? trip.stops[trip.stop].name : null;
    final progress = '$next|${trip.trips}';
    if (progress != _sentProgress) {
      _sentProgress = progress;
      _sync.setProgress(s, next, trip.trips);
    }
    // The position leaves the phone only during a trip.
    final p = trip.tripOn ? _vm.lastPoint?.position : null;
    final now = DateTime.now();
    if (p == null) {
      if (_sentPosition != null) _sync.setPosition(s, null, trip.forward);
      _sentPosition = null;
      _sentAt = null;
      return;
    }
    final age = _sentAt == null ? null : now.difference(_sentAt!).inSeconds;
    // Every 10 s while moving, every 30 s while standing so it stays fresh.
    if (age != null && (age < 10 || (age < 30 && p == _sentPosition))) return;
    _sentPosition = p;
    _sentAt = now;
    _sync.setPosition(s, p, trip.forward);
  }

  /// The distance to the vehicle ahead, or null when not on a trip.
  String? _gap(BuildContext context) {
    final trip = _vm.trip, p = _vm.lastPoint;
    if (trip == null || !trip.tripOn || p == null) return null;
    // Never say the road is clear when we could not look.
    if (_othersFailed) return context.tr('Not available');
    final others = _others;
    if (others == null) return null;
    final ahead = vehicleAhead(
      p.position,
      trip.forward,
      trip.route.roadLine,
      others,
      DateTime.now(),
    );
    if (ahead == null) return context.tr('None ahead');
    final distance = ahead.metres < 1000
        ? context.tr('{} m', [ahead.metres.round()])
        : context.tr('{} km', [(ahead.metres / 1000).toStringAsFixed(1)]);
    return '$distance · ${context.tr(ahead.name)}';
  }

  /// What the other person on this vehicle is telling us.
  Widget _partnerStrip(BuildContext context) {
    final status = partnerStatus(
      _crew,
      driving: _role == 'Driver',
      now: DateTime.now(),
    );
    return Container(
      key: const Key('partnerStrip'),
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: status.alert ? Colors.red.shade700 : kBorder,
          width: 1.5,
        ),
      ),
      child: Text(
        status.text,
        style: const TextStyle(color: kText, fontWeight: FontWeight.w700),
      ),
    );
  }

  Future<void> _openProfile() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const IdVerificationScreen()),
    );
    if (!mounted) return;
    // A shift cannot be running here (it needs a verified conductor), so a fresh view model is safe.
    setState(() {
      _vm.removeListener(_shareShift);
      _vm.dispose();
      _vm = ShiftViewModel(
        isVerified: ProfileStore.instance.isVerifiedConductor,
      );
      _vm.addListener(_shareShift);
    });
  }

  /// Ends the shift and keeps it in the Activity list.
  Future<void> _endShift() async {
    final s = _vm.shift;
    final conductor = _role != 'Driver';
    final tally = _vm.tally;
    final trips = conductor
        ? (tally?.sawDriver ?? false ? tally!.trips : null)
        : _vm.trip?.trips;
    await _vm.end();
    if (s == null) return;
    await ShiftHistoryStore.instance.add(ShiftRecord(
      vehicleName: s.vehicle.name,
      plate: s.vehicle.plate,
      from: s.route.from,
      to: s.route.to,
      role: _role,
      startedAt: s.startedAt,
      endedAt: DateTime.now(),
      trips: trips,
      passengers: conductor ? tally?.passengers : null,
      cash: conductor ? tally?.cash : null,
    ));
    if (!conductor || tally == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.tr('Shift summary')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(c.tr('Trips: {}', [trips ?? '–'])),
            Text(c.tr('Passengers: {}', [tally.passengers])),
            const SizedBox(height: 8),
            Text(
              c.tr('Cash to hand over: Rs {}', [tally.cash]),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(c.tr('Done')),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _tick?.cancel();
    _stopWatching();
    _vm.removeListener(_shareShift);
    _vm.dispose();
    super.dispose();
  }

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: kMuted),
    floatingLabelStyle: const TextStyle(color: kViolet),
    filled: true,
    fillColor: kCard,
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: kBorder, width: 1.5),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: kBorder, width: 1.5),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: kViolet, width: 2),
    ),
  );

  String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final p = _vm.lastPoint;
        return PopScope(
          canPop: !_vm.isActive,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(context.tr('End your shift before leaving.')),
                ),
              );
            }
          },
          child: Scaffold(
            backgroundColor: kBg,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              foregroundColor: kText,
              elevation: 0,
              title: Text(
                context.tr(
                  _role == 'Driver' ? 'Driver shift' : 'Conductor shift',
                ),
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            floatingActionButton: const SosButton(),
            body: SafeArea(
              child: ListView(
                // Room at the bottom so the SOS button covers nothing.
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
                children: [
                  if (_vm.isActive) _partnerStrip(context),
                  if (!_vm.isVerified)
                    Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: kCardActive,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kAccent, width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr(
                              'Only verified conductors can start a shift.',
                            ),
                            style: const TextStyle(
                              color: kText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            context.tr(
                              'Choose the Conductor / Driver profile and upload your ID to get verified.',
                            ),
                            style: const TextStyle(color: kMuted),
                          ),
                          TextButton(
                            onPressed: _openProfile,
                            child: Text(context.tr('Verify my ID')),
                          ),
                        ],
                      ),
                    ),
                  DropdownButtonFormField<BusRoute>(
                    initialValue: _vm.route,
                    decoration: _decoration(context.tr('Route')),
                    items: [
                      for (final r in BusRoute.all)
                        DropdownMenuItem(
                          value: r,
                          child: Text(
                            '${context.tr(r.from)} → ${context.tr(r.to)}',
                          ),
                        ),
                    ],
                    onChanged: _vm.isActive ? null : (r) => _vm.selectRoute(r!),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<Vehicle>(
                    initialValue: _vm.vehicle,
                    decoration: _decoration(context.tr('Vehicle')),
                    items: [
                      for (final v in Vehicle.all)
                        DropdownMenuItem(
                          value: v,
                          child: Text(
                            '${context.tr(v.name)} · ${context.tr(v.plate)}',
                          ),
                        ),
                    ],
                    onChanged: _vm.isActive
                        ? null
                        : (v) => _vm.selectVehicle(v!),
                  ),
                  const SizedBox(height: 24),
                  if (_vm.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        _vm.error!,
                        style: TextStyle(color: Colors.red.shade700),
                      ),
                    ),
                  if (_vm.isActive)
                    Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 24),
                      decoration: BoxDecoration(
                        color: kCardActive,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kAccent, width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('Shift is live'),
                            style: TextStyle(
                              color: kText,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            context.tr('Since {} · {} updates sent', [
                              _hhmm(_vm.shift!.startedAt),
                              _vm.broadcastCount,
                            ]),
                            style: const TextStyle(color: kMuted),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            p == null
                                ? context.tr('Waiting for GPS…')
                                : '${p.position.latitude.toStringAsFixed(5)}, ${p.position.longitude.toStringAsFixed(5)} · ${context.tr('{} km/h', [p.speedKmh.round()])}',
                            style: const TextStyle(color: kText),
                          ),
                          if (_vm.correctedMetres > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              context.tr('Corrected to the road ({} m)', [
                                _vm.correctedMetres,
                              ]),
                              style: const TextStyle(color: kMuted),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (_vm.isActive)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: _role == 'Driver'
                          ? DriverDashboard(
                              shift: _vm.shift!,
                              sync: _sync,
                              trip: _vm.trip,
                              gap: _gap(context),
                              breakDue: _vm.breakDue,
                              onBreakTaken: _vm.tookBreak,
                            )
                          : ConductorDashboard(
                              shift: _vm.shift!,
                              sync: _sync,
                              tally: _vm.tally,
                            ),
                    ),
                  if (_vm.isActive)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: _role == 'Driver'
                          ? DriverDashboard(shift: _vm.shift!, sync: _sync)
                          : ConductorDashboard(shift: _vm.shift!, sync: _sync),
                    ),
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _vm.isActive ? _endShift : _vm.start,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _vm.isActive ? kText : kAccent,
                        foregroundColor: _vm.isActive
                            ? Colors.white
                            : kOnAccent,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                      child: Text(
                        context.tr(_vm.isActive ? 'End shift' : 'Start shift'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
