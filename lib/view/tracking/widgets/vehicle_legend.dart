import 'package:flutter/material.dart';
import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/constants/app_colors.dart';
import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/model/favourite_model.dart';
import 'package:sajilyatra/repository/favourites_store.dart';
import 'package:sajilyatra/view/favourites/favourites_screen.dart';
import 'package:sajilyatra/view/fare_calculator_screen.dart';
import 'package:sajilyatra/view/routes/route_directory_screen.dart';
import 'package:sajilyatra/view/stops/nearby_stops_screen.dart';
import 'package:sajilyatra/view/tracking/widgets/low_data_feed.dart';
import 'package:sajilyatra/view/tracking/widgets/vehicle_marker.dart';
import 'package:sajilyatra/view/widgets/sajil_vehicle_icons.dart';
import 'package:sajilyatra/viewmodel/live_tracking_view_model.dart';

/// Bottom panel shown when no vehicle is selected: explains the icons and
/// lets the user filter visible vehicles by type.
class VehicleLegend extends StatelessWidget {
  final LiveTrackingViewModel vm;
  final void Function(Favourite)? onOpenFavourite; // the map opens it
  final FavouritesStore? favourites; // tests pass their own
  const VehicleLegend(
      {super.key, required this.vm, this.onOpenFavourite, this.favourites});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: const BoxDecoration(
        color: kBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 12)],
      ),
      child: SafeArea(
        top: false,
        // Scrolls on a small screen instead of overflowing.
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.5),
          // shrinkWrap: only as tall as its content, up to the limit above.
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                    color: kBorder, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Text(context.tr('Live vehicles'),
                style: TextStyle(
                    color: kText, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(context.tr('Tap a vehicle on the map to follow it. Tap a type to show or hide it.'),
                style: TextStyle(color: kMuted, fontSize: 12)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final t in VehicleType.values)
                  FilterChip(
                    avatar: CircleAvatar(
                      radius: 12,
                      backgroundColor: styleOf(t).color,
                      child: SajilVehicleIcon(styleOf(t).vehicle,
                          size: 16, color: styleOf(t).onColor),
                    ),
                    label: Text(context.tr(t.label)),
                    selected: !vm.hiddenTypes.contains(t),
                    onSelected: (_) => vm.toggleType(t),
                    selectedColor: kCardActive,
                    backgroundColor: kBg,
                    checkmarkColor: kText,
                    side: const BorderSide(color: kBorder),
                  ),
                FilterChip(
                  avatar: const Icon(Icons.shield, size: 16, color: kViolet),
                  label: Text(context.tr('Safe stops only')),
                  selected: vm.safeStopsOnly,
                  onSelected: (_) => vm.toggleSafeStopsOnly(),
                  selectedColor: kCardActive,
                  backgroundColor: kBg,
                  checkmarkColor: kText,
                  side: const BorderSide(color: kBorder),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(context.tr('After 7 PM, safe stops are highlighted on the map.'),
                style: const TextStyle(color: kMuted, fontSize: 12)),
            const SizedBox(height: 12),
            _favourites(context),
            const LowDataSwitch(),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('browse-routes'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const RouteDirectoryScreen()),
                ),
                icon: const Icon(Icons.route_outlined),
                label: Text(context.tr('Browse routes')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kText,
                  side: const BorderSide(color: kBorder, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('nearby-stops'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const NearbyStopsScreen()),
                ),
                icon: const Icon(Icons.near_me_outlined),
                label: Text(context.tr('Stops near me')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kText,
                  side: const BorderSide(color: kBorder, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const FareCalculatorScreen(),
                  ),
                ),
                icon: const Icon(Icons.calculate_outlined),
                label: const Text('Calculate fare'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kText,
                  side: const BorderSide(color: kBorder, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
          ],
        ),
            ],
          ),
        ),
      ),
    );
  }

  /// US 4.6: the saved routes and stops, one tap away on the home screen.
  Widget _favourites(BuildContext context) {
    final store = favourites ?? FavouritesStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(context.tr('Favourites'),
                  style: const TextStyle(
                      color: kText, fontSize: 14, fontWeight: FontWeight.w700)),
            ),
            TextButton(
              key: const Key('see-all-favourites'),
              onPressed: () async {
                final f = await Navigator.push<Favourite>(
                    context,
                    MaterialPageRoute(
                        builder: (_) => FavouritesScreen(store: favourites)));
                if (f != null) onOpenFavourite?.call(f);
              },
              child: Text(context.tr('See all')),
            ),
          ]),
          if (store.items.isEmpty)
            Text(context.tr('Tap the heart on a vehicle or a stop to save it here.'),
                style: const TextStyle(color: kMuted, fontSize: 12))
          else
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final f in store.items.take(4))
                  ActionChip(
                    key: Key('chip-${f.id}'),
                    avatar: f.route != null
                        ? SajilVehicleIcon(sajilVehicleOf(f.route!.type), size: 18)
                        : const Icon(Icons.place_outlined, size: 16, color: kViolet),
                    label: Text(context.tr(f.name), overflow: TextOverflow.ellipsis),
                    onPressed: () => onOpenFavourite?.call(f),
                    backgroundColor: kBg,
                    side: const BorderSide(color: kBorder),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
