import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sajilyatra/repository/favourites_store.dart';
import 'package:sajilyatra/repository/profile_store.dart';
import 'package:sajilyatra/view/shift/shift_screen.dart';
import 'package:sajilyatra/view/tracking/vehicle_choice_screen.dart';

/// Where a logged-in user lands: conductors on their shift screen, everyone
/// else on the live map.
Widget homeScreen() => ProfileStore.instance.role == 'Conductor / Driver'
    ? const ShiftScreen()
    : const VehicleChoiceScreen();

/// After login or "Continue as guest": riders first choose their vehicle,
/// conductors go straight to their shift. This also applies to guest riders.
/// going back to login).
void goHome(BuildContext context) {
  // Bring this account's favourites from the server (does nothing for a guest).
  unawaited(FavouritesStore.instance.syncWithAccount());
  Navigator.pushAndRemoveUntil(
    context,
    MaterialPageRoute(
        builder: (_) => ProfileStore.instance.role == 'Conductor / Driver'
            ? const ShiftScreen()
            : const VehicleChoiceScreen()),
    (_) => false,
  );
}
