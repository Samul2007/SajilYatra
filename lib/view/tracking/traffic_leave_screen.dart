import 'package:flutter/material.dart';
import 'package:sajilyatra/constants/app_colors.dart';
import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/model/route_directory_model.dart';
import 'package:sajilyatra/model/traffic_leave_plan.dart';
import 'package:sajilyatra/repository/route_directory_store.dart';
import 'package:sajilyatra/repository/traffic_leave_service.dart';

/// Plan one direct bus trip and receive a notification when it is time to leave.
class TrafficLeaveScreen extends StatefulWidget {
  final String? from, to;
  const TrafficLeaveScreen({super.key, this.from, this.to});

  @override
  State<TrafficLeaveScreen> createState() => _TrafficLeaveScreenState();
}

class _TrafficLeaveScreenState extends State<TrafficLeaveScreen> {
  final _service = TrafficLeaveService.instance;
  DateTime _arrival = DateTime.now().add(const Duration(hours: 1));
  String? _from, _to;
  int _walking = 5, _waiting = 5;
  TrafficLeavePlan? _preview, _active;
  bool _busy = false;
  String? _message;

  List<DirectoryRoute> get _routes => [
    for (final route in RouteDirectoryStore.instance.routes) ...[
      route,
      DirectoryRoute(
        name: route.name,
        from: route.to,
        to: route.from,
        plate: route.plate,
        operator: route.operator,
        type: route.type,
        stops: route.stops.reversed.toList(),
      ),
    ],
  ];
  List<String> get _stops => {
    for (final route in _routes)
      for (final stop in route.stops) stop.name,
  }.toList()..sort();

  @override
  void initState() {
    super.initState();
    _from = widget.from;
    _to = widget.to;
    _load();
  }

  Future<void> _load() async {
    try {
      await _service.loadConfiguration();
      if (!mounted) return;
      setState(() {});
      final plan = await _service.current();
      if (!mounted || plan == null) return;
      setState(() {
        _active = plan;
        if (widget.from == null && widget.to == null) {
          _from = plan.from;
          _to = plan.to;
          _arrival = plan.arrivalAt;
          _walking = plan.walkingMinutes;
          _waiting = plan.waitingMinutes;
          _preview = plan;
        }
      });
    } catch (_) {
      // The planner can still open if the platform service is unavailable.
    }
  }

  DirectoryRoute? get _route {
    if (_from == null || _to == null || _from == _to) return null;
    DirectoryRoute? best;
    var shortest = 1 << 30;
    for (final route in _routes) {
      final a = route.stops.indexWhere((s) => s.name == _from);
      final b = route.stops.indexWhere((s) => s.name == _to);
      if (a >= 0 && b > a && b - a < shortest) {
        best = route;
        shortest = b - a;
      }
    }
    return best;
  }

  void _changed() => setState(() {
    _preview = null;
    _message = null;
  });

  String _clock(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _arrival.isBefore(now) ? now : _arrival,
      firstDate: now,
      lastDate: now.add(const Duration(days: 7)),
    );
    if (date == null || !mounted) return;
    _arrival = DateTime(
      date.year,
      date.month,
      date.day,
      _arrival.hour,
      _arrival.minute,
    );
    _changed();
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_arrival),
      initialEntryMode: TimePickerEntryMode.input,
    );
    if (time == null || !mounted) return;
    _arrival = DateTime(
      _arrival.year,
      _arrival.month,
      _arrival.day,
      time.hour,
      time.minute,
    );
    _changed();
  }

  Future<void> _estimate() async {
    final route = _route;
    if (route == null || !_arrival.isAfter(DateTime.now())) {
      setState(
        () => _message = 'Choose a direct route and a future arrival time.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _preview = null;
    });
    try {
      final plan = await _service.estimate(
        route: route,
        fromIndex: route.stops.indexWhere((s) => s.name == _from),
        toIndex: route.stops.indexWhere((s) => s.name == _to),
        arrival: _arrival,
        walkingMinutes: _walking,
        waitingMinutes: _waiting,
        title: context.tr('Time to leave'),
        body: context.tr('Leave now for {} to arrive by {}.', [
          context.tr(_to!),
          _clock(_arrival),
        ]),
      );
      if (mounted) setState(() => _preview = plan);
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'Live traffic is unavailable. Check your connection and TomTom key.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enable() async {
    final plan = _preview;
    if (plan == null) return;
    if (!plan.arrivalAt.isAfter(DateTime.now())) {
      setState(() => _message = 'Choose a future arrival time.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (!await _service.requestPermission()) {
        if (mounted) {
          setState(
            () => _message =
                'Allow notifications in your device settings to enable alerts.',
          );
        }
        return;
      }
      await _service.schedule(plan);
      if (mounted) {
        setState(() {
          _active = plan;
          _message = 'Leave alert enabled.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not schedule the alert.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    setState(() => _busy = true);
    try {
      await _service.cancel();
      if (mounted) {
        setState(() {
          _active = null;
          _message = 'Leave alert cancelled.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not cancel the alert.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stops = _stops;
    final from = stops.contains(_from) ? _from : null;
    final to = stops.contains(_to) ? _to : null;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(context.tr('Traffic leave alerts'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text(
            context.tr(
              'Choose when you need to arrive. We will check traffic and alert you when to leave.',
            ),
            style: const TextStyle(color: kMuted, height: 1.4),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey('leave-from-$from'),
            initialValue: from,
            decoration: InputDecoration(labelText: context.tr('Starting stop')),
            items: [
              for (final s in stops)
                DropdownMenuItem(value: s, child: Text(context.tr(s))),
            ],
            onChanged: _busy
                ? null
                : (v) {
                    _from = v;
                    if (_to == v) _to = null;
                    _changed();
                  },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('leave-to-$to'),
            initialValue: to,
            decoration: InputDecoration(
              labelText: context.tr('Destination stop'),
            ),
            items: [
              for (final s in stops.where((s) => s != from))
                DropdownMenuItem(value: s, child: Text(context.tr(s))),
            ],
            onChanged: _busy
                ? null
                : (v) {
                    _to = v;
                    _changed();
                  },
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickDate,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(context.tr('Arrival date: {}', [_date(_arrival)])),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickTime,
            icon: const Icon(Icons.schedule),
            label: Text(context.tr('Arrival time: {}', [_clock(_arrival)])),
          ),
          const SizedBox(height: 12),
          _buffer('Walk to stop', _walking, (v) {
            _walking = v;
            _changed();
          }),
          _buffer('Wait at stop', _waiting, (v) {
            _waiting = v;
            _changed();
          }),
          const SizedBox(height: 16),
          if (!_service.supported)
            Text(context.tr('Alerts are available on Android and iOS.'))
          else if (!_service.configured)
            Text(context.tr('Add a TomTom API key to check live traffic.'))
          else
            FilledButton.icon(
              onPressed: _busy || _route == null ? null : _estimate,
              icon: const Icon(Icons.traffic_outlined),
              label: Text(context.tr('Check live traffic')),
            ),
          if (from != null && to != null && _route == null)
            Text(
              context.tr('Choose stops on the same direct bus route.'),
              style: const TextStyle(color: kMuted),
            ),
          if (_preview case final p?) ...[
            const SizedBox(height: 16),
            Card(
              color: kCard,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.leaveAt.isAfter(DateTime.now())
                          ? context.tr('Leave at {}', [
                              '${_date(p.leaveAt)} ${_clock(p.leaveAt)}',
                            ])
                          : context.tr('Leave now'),
                      style: const TextStyle(
                        color: kText,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      context.tr('Road time with traffic: {} min', [
                        p.rideMinutes,
                      ]),
                    ),
                    Text(
                      context.tr('Traffic checked at {}', [
                        _clock(p.checkedAt),
                      ]),
                      style: const TextStyle(color: kMuted),
                    ),
                  ],
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _busy ? null : _enable,
              icon: const Icon(Icons.notifications_active_outlined),
              label: Text(context.tr('Enable leave alert')),
            ),
          ],
          if (_active case final p?) ...[
            const SizedBox(height: 12),
            Text(
              context.tr('Active alert for {}', [context.tr(p.to)]),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextButton(
              onPressed: _busy ? null : _cancel,
              child: Text(context.tr('Cancel alert')),
            ),
          ],
          if (_busy) const LinearProgressIndicator(),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                context.tr(_message!),
                style: const TextStyle(color: kMuted),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            context.tr(
              'Bus time includes a 15% allowance over road time. Alerts are estimates and may be delayed by the device.',
            ),
            style: const TextStyle(color: kMuted, fontSize: 12, height: 1.4),
          ),
          if (_service.supported &&
              Theme.of(context).platform == TargetPlatform.iOS)
            Text(
              context.tr('On iOS, traffic refreshes when you reopen the app.'),
              style: const TextStyle(color: kMuted, fontSize: 12),
            ),
        ],
      ),
    );
  }

  Widget _buffer(String label, int value, ValueChanged<int> change) =>
      DropdownButtonFormField<int>(
        key: ValueKey('$label-$value'),
        initialValue: value,
        decoration: InputDecoration(labelText: context.tr(label)),
        items: [
          for (var i = 0; i <= 30; i += 5)
            DropdownMenuItem(value: i, child: Text(context.tr('{} min', [i]))),
        ],
        onChanged: _busy
            ? null
            : (v) {
                if (v != null) change(v);
              },
      );
}
