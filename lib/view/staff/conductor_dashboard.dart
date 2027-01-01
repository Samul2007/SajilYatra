import 'package:flutter/material.dart';
import 'package:sajilyatra/constants/app_colors.dart';
import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/model/conductor_tally.dart';
import 'package:sajilyatra/model/fare_model.dart';
import 'package:sajilyatra/model/seat_status_model.dart';
import 'package:sajilyatra/model/shift_model.dart';
import 'package:sajilyatra/repository/fare_data_store.dart';
import 'package:sajilyatra/repository/seat_status_store.dart';
import 'package:sajilyatra/repository/staff_sync_repo.dart';

/// Conductor tools: fares with discounts, the cash tally, the passenger count
/// and the seat status that commuters see.
class ConductorDashboard extends StatefulWidget {
  final Shift shift;
  final StaffSyncRepo sync;
  final ConductorTally? tally; // the shift's totals; made here if not given
  const ConductorDashboard({
    super.key,
    required this.shift,
    required this.sync,
    this.tally,
  });

  @override
  State<ConductorDashboard> createState() => _ConductorDashboardState();
}

class _ConductorDashboardState extends State<ConductorDashboard> {
  int _from = 0;
  late int _to = widget.shift.route.stops.length - 1;
  // How many of each kind are paying now; null = full fare.
  final _people = <Concession?, int>{null: 1};
  ConductorTally? _own;

  ConductorTally get _tally => widget.tally ?? (_own ??= ConductorTally());

  void _change(Concession? type, int by) =>
      setState(() => _people[type] = (_people[type] ?? 0) + by);

  void _collect(int people, int amount) => setState(() {
    _tally.collect(people, amount);
    _people
      ..clear()
      ..[null] = 1;
  });

  void _setSeat(SeatStatus s) {
    SeatStatusStore.instance.set(widget.shift.route, s);
    widget.sync.setSeat(widget.shift, s);
  }

  @override
  Widget build(BuildContext context) {
    final stops = widget.shift.route.stops;
    final valid = _from != _to;
    final lo = _from < _to ? _from : _to;
    final hi = _from < _to ? _to : _from;
    const types = <Concession?>[null, ...Concession.values];
    // Each person's fare is rounded on its own, as on the passenger's phone.
    final fares = <Concession?, int>{
      for (final t in types)
        t: valid
            ? FareDataStore.instance
                  .quote(widget.shift.route, lo, hi, concession: t)
                  .payable
            : 0,
    };
    var people = 0, total = 0;
    for (final t in types) {
      final n = _people[t] ?? 0;
      people += n;
      total += n * fares[t]!;
    }
    final tally = _tally;
    final suggested = suggestSeat(tally.onBoard, widget.shift.vehicle.seats);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: kBorder, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('Fare calculator'),
                style: const TextStyle(
                  color: kText,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _stopPicker(
                      context.tr('From'),
                      _from,
                      (i) => setState(() => _from = i),
                      stops,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _stopPicker(
                      context.tr('To'),
                      _to,
                      (i) => setState(() => _to = i),
                      stops,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final t in types)
                _Counter(
                  id: t?.name ?? 'full',
                  label: context.tr(t?.label ?? 'Full fare'),
                  detail: valid ? context.tr('Rs {}', [fares[t]!]) : null,
                  count: _people[t] ?? 0,
                  onChange: (by) => _change(t, by),
                ),
              const Divider(color: kBorder),
              Text(
                valid
                    ? context.tr('Rs {} for {} passenger(s)', [total, people])
                    : context.tr('Pick two different stops'),
                key: const Key('conductorTotal'),
                style: const TextStyle(
                  color: kText,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: valid && people > 0
                      ? () => _collect(people, total)
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: kAccent,
                    foregroundColor: kOnAccent,
                  ),
                  child: Text(context.tr('Fare collected')),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('Cash so far: Rs {} from {} passenger(s)', [
                        tally.cash,
                        tally.passengers,
                      ]),
                      style: const TextStyle(color: kMuted),
                    ),
                  ),
                  if (tally.canUndo)
                    TextButton(
                      onPressed: () => setState(tally.undo),
                      child: Text(context.tr('Undo')),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _Counter(
          id: 'onBoard',
          label: context.tr('On board now'),
          detail: context.tr('{} seats', [widget.shift.vehicle.seats]),
          count: tally.onBoard,
          onChange: (by) => setState(() => tally.board(by)),
        ),
        if (tally.onBoard > 0)
          Text(
            context.tr('Suggested: {}. Tap it to tell passengers.', [
              context.tr(suggested.label),
            ]),
            style: const TextStyle(color: kMuted),
          ),
        const SizedBox(height: 20),
        Text(
          context.tr('How full is the vehicle?'),
          style: const TextStyle(
            color: kText,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 10),
        ListenableBuilder(
          listenable: SeatStatusStore.instance,
          builder: (context, _) {
            final current = SeatStatusStore.instance
                .of(widget.shift.route)
                ?.status;
            return Row(
              children: [
                for (final s in SeatStatus.values) ...[
                  Expanded(
                    child: SizedBox(
                      height: 64,
                      child: ElevatedButton(
                        onPressed: () => _setSeat(s),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: current == s ? kAccent : kCard,
                          foregroundColor: kText,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: current == s ? kAccent : kBorder,
                              width: 1.5,
                            ),
                          ),
                        ),
                        child: Text(
                          context.tr(s.label),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                  if (s != SeatStatus.values.last) const SizedBox(width: 8),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _stopPicker(
    String label,
    int value,
    ValueChanged<int> onChanged,
    List<Stop> stops,
  ) => DropdownButtonFormField<int>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(
      labelText: label,
      filled: true,
      fillColor: kBg,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    items: [
      for (var i = 0; i < stops.length; i++)
        DropdownMenuItem(
          value: i,
          child: Text(
            context.tr(stops[i].name),
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: (i) => onChanged(i!),
  );
}

/// A label with − and + around a count.
class _Counter extends StatelessWidget {
  final String id; // for the button keys
  final String label;
  final String? detail;
  final int count;
  final ValueChanged<int> onChange;
  const _Counter({
    required this.id,
    required this.label,
    required this.count,
    required this.onChange,
    this.detail,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: kText, fontWeight: FontWeight.w600),
            ),
            if (detail != null)
              Text(
                detail!,
                style: const TextStyle(color: kMuted, fontSize: 12),
              ),
          ],
        ),
      ),
      IconButton(
        key: Key('less-$id'),
        onPressed: count > 0 ? () => onChange(-1) : null,
        icon: const Icon(Icons.remove_circle_outline),
      ),
      SizedBox(
        width: 32,
        child: Text(
          '$count',
          key: Key('count-$id'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: kText,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      IconButton(
        key: Key('more-$id'),
        onPressed: () => onChange(1),
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );
}
