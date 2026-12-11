import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/view/tracking/live_tracking_screen.dart';
import 'package:sajilyatra/view/tracking/vehicle_choice_screen.dart';

void main() {
  testWidgets('offers tempo, microbus and bus; a tap opens the map for it',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: VehicleChoiceScreen()));

    expect(find.text('Safa Tempo'), findsOneWidget);
    expect(find.text('Microbus'), findsOneWidget);
    expect(find.text('Big Bus'), findsOneWidget);

    await tester.tap(find.text('Big Bus'));
    await tester.pump(); // the vehicles loop forever, so never pumpAndSettle
    await tester.pump(const Duration(milliseconds: 500));

    final map = tester.widget<LiveTrackingScreen>(find.byType(LiveTrackingScreen));
    expect(map.only, VehicleType.bigBus);

    // Close the map so its simulated-vehicle timers are cancelled.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2)); // let the last timers fire
  });
}
