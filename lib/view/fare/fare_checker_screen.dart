import 'package:flutter/material.dart';
import 'package:sajilyatra/constants/app_colors.dart';
import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/l10n/language_toggle.dart';
import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/model/fare_model.dart';
import 'package:sajilyatra/model/profile_model.dart';
import 'package:sajilyatra/repository/account_store.dart';
import 'package:sajilyatra/repository/profile_store.dart';
import 'package:sajilyatra/view/fare/gazette_screen.dart';
import 'package:sajilyatra/view/fare/overcharge_report_screen.dart';
import 'package:sajilyatra/view/fare/trip_fare_screen.dart';
import 'package:sajilyatra/view/profile/id_verification_screen.dart';

/// Works out the official fare for a ride (US 5.1), with the student discount
/// (US 5.2) and the senior / disability concession (US 5.3). Open to guests.
class FareCheckerScreen extends StatefulWidget {
  final ProfileStore? profile; // tests pass their own
  final bool? isGuest; // tests set it; otherwise: nobody is logged in
  const FareCheckerScreen({super.key, this.profile, this.isGuest});

  @override
  State<FareCheckerScreen> createState() => _FareCheckerScreenState();
}

class _FareCheckerScreenState extends State<FareCheckerScreen> {
  final TextEditingController _distanceController = TextEditingController();
  late final ProfileStore _profile = widget.profile ?? ProfileStore.instance;
  BusRoute _route = BusRoute.all.first;
  int _from = 0;
  late int _to = _route.stops.length - 1;
  bool _student = false; // the student discount toggle
  bool _useDistanceInput = false;

  bool get _guest => widget.isGuest ?? !AccountStore.instance.loggedIn;

  // shortcut: for now a guest gets the concession for the profile type they
  // picked, with no ID check. Later only signed-in, verified profiles should
  // (US 5.2 / 5.3): delete `_guest ||` below when that is decided.
  bool get _verified => _guest || _profile.status == VerificationStatus.verified;
  bool get _canUseStudent => _profile.role == 'Student' && _verified;

  @override
  void dispose() {
    _distanceController.dispose();
    super.dispose();
  }

  void _pickRoute(BusRoute r) => setState(() {
        _route = r;
        _from = 0;
        _to = r.stops.length - 1;
      });

  void _showRule(Concession c) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr(c.label)),
        content: Text(context.tr(c.rule)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.tr('Done'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _profile,
      builder: (context, _) {
        final auto = automaticConcession(_profile.role, verified: _verified);
        final concession = auto ??
            (_student && _canUseStudent ? Concession.student : null);
        final manualKm = double.tryParse(_distanceController.text.trim());
        final validManualKm = manualKm != null &&
            manualKm.isFinite &&
            manualKm > 0;
        final same = !_useDistanceInput && _from == _to;
        final quote = _useDistanceInput
            ? validManualKm
                ? FareQuote(manualKm, _route.type,
                    slabFor(_route.type, manualKm), concession)
                : null
            : same
                ? null
                : calculateFare(_route, _from, _to, concession: concession);
        return Scaffold(
          backgroundColor: kBg,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            foregroundColor: kText,
            title: Text(context.tr('Fare checker'),
                style: const TextStyle(
                    color: kText, fontSize: 22, fontWeight: FontWeight.bold)),
            actions: [
              IconButton(
                tooltip: context.tr('Fare notice'),
                icon: const Icon(Icons.description_outlined),
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const GazetteScreen())),
              ),
              IconButton(
                tooltip: context.tr('My overcharge reports'),
                icon: const Icon(Icons.history),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const OverchargeReportsScreen())),
              ),
              const LanguageToggle(),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                _label(context.tr('Vehicle')),
                DropdownButtonFormField<BusRoute>(
                  key: const Key('route'),
                  initialValue: _route,
                  isExpanded: true,
                  decoration: _box(),
                  items: [
                    for (final r in BusRoute.all)
                      DropdownMenuItem(
                          value: r,
                          child: Text(
                              '${context.tr(r.vehicleName)} · ${context.tr(r.from)} → ${context.tr(r.to)}',
                              overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (r) => r == null ? null : _pickRoute(r),
                ),
                const SizedBox(height: 16),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Select stops'), icon: Icon(Icons.place_outlined)),
                    ButtonSegment(value: true, label: Text('Enter distance'), icon: Icon(Icons.straighten)),
                  ],
                  selected: {_useDistanceInput},
                  onSelectionChanged: (value) =>
                      setState(() => _useDistanceInput = value.first),
                ),
                const SizedBox(height: 16),
                if (_useDistanceInput)
                  TextField(
                    key: const Key('distance-km'),
                    controller: _distanceController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: _box().copyWith(
                      labelText: 'Distance in kilometers',
                      hintText: 'e.g. 7.5',
                      helperText: 'Enter the one-way distance in kilometers.',
                    ),
                  )
                else ...[
                _label(context.tr('Boarding stop')),
                _stopPicker('from', _from, (i) => setState(() => _from = i)),
                const SizedBox(height: 16),
                _label(context.tr('Alighting stop')),
                _stopPicker('to', _to, (i) => setState(() => _to = i)),
                ],
                const SizedBox(height: 20),
                _studentToggle(),
                if (auto != null) _autoNote(auto) else _unverifiedNote(),
                const SizedBox(height: 20),
                if (quote == null)
                  Text(
                      context.tr(_useDistanceInput
                          ? 'Enter a distance greater than 0 km.'
                          : 'Choose two different stops.'),
                      style: const TextStyle(color: kMuted))
                else
                  _result(quote),
                if (quote != null) _legsButton(quote),
                if (quote != null) _reportButton(quote),
                const SizedBox(height: 16),
                Text(
                    context.tr(
                        'Valley fare table from the Bagmati Province government. Check the latest notice before relying on it.'),
                    style: const TextStyle(color: kMuted, fontSize: 12, height: 1.4)),
                TextButton(
                  key: const Key('open-gazette'),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const GazetteScreen())),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(context.tr('Read the fare notice'))),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: const TextStyle(
                color: kMuted, fontSize: 12, fontWeight: FontWeight.w600)),
      );

  InputDecoration _box() => InputDecoration(
        filled: true,
        fillColor: kCard,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: kBorder, width: 1.5)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: kViolet, width: 2)),
      );

  // The key changes with the route and value, so the box redraws when they do.
  Widget _stopPicker(String name, int value, ValueChanged<int> onChanged) =>
      DropdownButtonFormField<int>(
        key: ValueKey('$name:${_route.vehicleName}:$value'),
        initialValue: value,
        isExpanded: true,
        decoration: _box(),
        items: [
          for (var i = 0; i < _route.stops.length; i++)
            DropdownMenuItem(
                value: i, child: Text(context.tr(_route.stops[i].name))),
        ],
        onChanged: (i) => i == null ? null : onChanged(i),
      );

  // US 5.2: only a verified student can switch it on.
  Widget _studentToggle() {
    // Material (not a coloured box) so the switch row's ink shows.
    return Material(
      color: kCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: kBorder, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            key: const Key('student-toggle'),
            value: _student && _canUseStudent,
            onChanged: _canUseStudent ? (v) => setState(() => _student = v) : null,
            title: Text(context.tr('Student discount ({}%)', [Concession.student.percent]),
                style: const TextStyle(color: kText, fontWeight: FontWeight.w600)),
            activeThumbColor: kViolet,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              _canUseStudent
                  ? context.tr('Show your valid student ID card to the conductor.')
                  : context.tr('Only verified student profiles can use this.'),
              style: const TextStyle(color: kMuted, fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  // US 5.3: the rate used, and a way to read the rule behind it.
  Widget _autoNote(Concession c) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(
          children: [
            const Icon(Icons.verified_outlined, color: kViolet, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                  context.tr('{} concession applied: {}% off', [context.tr(c.label), c.percent]),
                  key: const Key('auto-note'),
                  style: const TextStyle(color: kText, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );

  // Senior / disability profiles whose ID is not verified yet pay the full
  // fare, so say why and how to fix it instead of silently showing no discount.
  Widget _unverifiedNote() {
    final c = _profile.role == 'Senior Citizen'
        ? Concession.senior
        : _profile.role == 'Person with disability'
            ? Concession.disability
            : null;
    if (c == null || _verified) return const SizedBox.shrink();
    final text = switch (_profile.status) {
      VerificationStatus.pending =>
        'Your ID is being checked. The {}% {} concession starts once it is verified.',
      VerificationStatus.rejected =>
        'Your ID was rejected. Upload it again to get the {}% {} concession.',
      _ => 'Upload your ID to get the {}% {} concession.',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr(text, [c.percent, context.tr(c.label)]),
              key: const Key('unverified-note'),
              style: const TextStyle(color: kText, height: 1.4)),
          TextButton(
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const IdVerificationScreen())),
            child: Text(context.tr('Open profile')),
          ),
        ],
      ),
    );
  }

  Widget _result(FareQuote q) {
    final c = q.concession;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCardActive,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kAccent, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _line(context.tr('Distance'), '${q.km.toStringAsFixed(1)} km'),
          _line(
              context.tr('Fare slab'),
              q.slab.isLast
                  ? context.tr('Over {} km', [valleySlabs[valleySlabs.length - 2].upToKm.round()])
                  : context.tr('Up to {} km', [q.slab.upToKm.round()])),
          _line(context.tr('Full fare'), 'Rs ${q.fullFare}',
              key: const Key('full-fare')),
          if (c != null) ...[
            _line(context.tr('Concession'),
                '${context.tr(c.label)} · ${c.percent}%'),
            const Divider(color: kBorder),
          ],
          Row(
            children: [
              Expanded(
                  child: Text(context.tr('You pay'),
                      style: const TextStyle(
                          color: kText, fontSize: 16, fontWeight: FontWeight.w700))),
              Text('Rs ${q.payable}',
                  key: const Key('payable'),
                  style: const TextStyle(
                      color: kText, fontSize: 28, fontWeight: FontWeight.w800)),
            ],
          ),
          if (c != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _showRule(c),
                child: Text(context.tr('View rule')),
              ),
            ),
        ],
      ),
    );
  }

  // US 5.4: a trip that changes vehicles, with a fare for each leg.
  Widget _legsButton(FareQuote q) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton.icon(
          key: const Key('trip-legs'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TripFareScreen(
                  route: _route, from: _from, to: _to, concession: q.concession),
            ),
          ),
          icon: const Icon(Icons.alt_route),
          label: Text(context.tr('Trip with several vehicles')),
          style: OutlinedButton.styleFrom(
            foregroundColor: kText,
            minimumSize: const Size.fromHeight(48),
            side: const BorderSide(color: kBorder, width: 1.5),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28)),
          ),
        ),
      );

  // US 5.6: the conductor asked for more than the fare shown above.
  Widget _reportButton(FareQuote q) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton.icon(
          key: const Key('report-overcharge'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OverchargeReportScreen(
                route: _route,
                boarding: _route.stops[_from].name,
                alighting: _route.stops[_to].name,
                officialFare: q.payable,
              ),
            ),
          ),
          icon: const Icon(Icons.flag_outlined),
          label: Text(context.tr('Charged more? Report it')),
          style: OutlinedButton.styleFrom(
            foregroundColor: kText,
            minimumSize: const Size.fromHeight(48),
            side: const BorderSide(color: kBorder, width: 1.5),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28)),
          ),
        ),
      );

  Widget _line(String label, String value, {Key? key}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Expanded(
                child: Text(label, style: const TextStyle(color: kMuted))),
            Text(value,
                key: key,
                style: const TextStyle(color: kText, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}
