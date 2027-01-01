import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/repository/location_repo.dart';
import 'package:sajilyatra/repository/phone_gps.dart';

/// Makes the phone ring and vibrate and shows "your stop is near"
/// (AlarmPlayer.kt). The noise stops by itself after a minute.
class AlarmSound {
  const AlarmSound();
  static const _channel = MethodChannel('sajilyatra/alarm');

  Future<void> start(String stop) async {
    try {
      await _channel.invokeMethod<void>('start', {
        'title': trNow('Your stop is near'),
        'text': trNow(
            '{} is about 200 m ahead. Get ready to get off.', [trNow(stop)]),
      });
    } catch (_) {
      // Not Android: at least a buzz and a beep.
      HapticFeedback.vibrate();
      SystemSound.play(SystemSoundType.alert);
    }
  }

  /// Asks to be allowed to show that notification.
  Future<void> allowNotifications() async {
    try {
      await const MethodChannel('sajilyatra/traffic_leave').invokeMethod<bool>('permission');
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {}
  }
}

/// "Wake me before my stop" (US 9.2): rings 200 m before the chosen stop.
///
/// It follows the phone's GPS. Android uses a foreground location notification
/// to keep tracking while the screen is off.
/// shortcut: forgotten when the app is closed completely.
class AlightAlarm extends ChangeNotifier {
  AlightAlarm({this.sound = const AlarmSound(), this.positions});
  static final instance = AlightAlarm();

  static const ringAt = 200.0; // metres before the stop
  static const _metres = Distance();

  final AlarmSound sound;
  final Stream<LatLng> Function()? positions; // tests pass their own GPS

  Stop? stop; // where the user gets off, null = no alarm
  bool ringing = false;
  StreamSubscription<LatLng>? _gps;

  /// Rings before [s] from now on.
  Future<bool> set(Stop s) async {
    await cancel();
    if (positions == null) {
      // Asks for the location permission the first time.
      final position = await LocationProvider.device().current();
      if (position == null) return false;
      await sound.allowNotifications();
    }
    stop = s;
    notifyListeners();
    _gps = (positions ?? _phoneGps)().listen(check, onError: (_) {
      cancel();
    });
    return true;
  }

  void check(LatLng here) {
    final s = stop;
    if (s == null || ringing || _metres(here, s.position) > ringAt) return;
    ringing = true;
    notifyListeners();
    sound.start(s.name);
  }

  /// Switches the alarm off, whether it is ringing or still waiting.
  Future<void> cancel() async {
    final wasRinging = ringing;
    final gps = _gps;
    final had = stop != null;
    _gps = null;
    stop = null;
    ringing = false;
    if (had) notifyListeners();
    if (wasRinging) await sound.stop();
    await gps?.cancel();
  }

  static Stream<LatLng> _phoneGps() {
    final settings = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
            intervalDuration: const Duration(seconds: 3),
            foregroundNotificationConfig: ForegroundNotificationConfig(
              notificationTitle: trNow('Stop alarm is on'),
              notificationText: trNow('We will wake you before your stop.'),
              enableWakeLock: true,
            ),
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.high, distanceFilter: 10);
    return PhoneGps.instance
        .watch(background: settings)
        .map((p) => LatLng(p.latitude, p.longitude));
  }
}
