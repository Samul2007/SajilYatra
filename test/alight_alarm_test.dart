import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/repository/alight_alarm.dart';

class _Sound extends AlarmSound {
  int starts = 0;
  int stops = 0;

  @override
  Future<void> start(String stop) async => starts++;

  @override
  Future<void> stop() async => stops++;
}

void main() {
  test('rings once within 200 metres and stops when cancelled', () async {
    final positions = StreamController<LatLng>.broadcast(sync: true);
    final sound = _Sound();
    final alarm = AlightAlarm(sound: sound, positions: () => positions.stream);
    const stop = Stop('Test stop', LatLng(27.7, 85.3));
    expect(await alarm.set(stop), isTrue);
    positions.add(const LatLng(27.71, 85.3));
    expect(alarm.ringing, isFalse);
    positions.add(const LatLng(27.701, 85.3));
    positions.add(stop.position);
    expect(alarm.ringing, isTrue);
    expect(sound.starts, 1);
    await alarm.cancel();
    expect(alarm.stop, isNull);
    expect(sound.stops, 1);
    await positions.close();
    alarm.dispose();
  });
}
