import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:sajilyatra/model/route_directory_model.dart';
import 'package:sajilyatra/model/traffic_leave_plan.dart';

/// Live road estimates and native notification scheduling for one active trip.
class TrafficLeaveService {
  static const _channel = MethodChannel('sajilyatra/traffic_leave');
  static const _key = String.fromEnvironment('TOMTOM_API_KEY');
  static final instance = TrafficLeaveService();
  String _localKey = '';
  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  String get _effectiveKey => _key.isNotEmpty ? _key : _localKey;
  bool get configured => _effectiveKey.isNotEmpty;
  AppLifecycleListener? _lifecycle;

  /// Android can read the ignored local configuration during its build.
  Future<void> loadConfiguration() async {
    if (_key.isNotEmpty ||
        !supported ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      _localKey = await _channel.invokeMethod<String>('getLocalKey') ?? '';
    } on MissingPluginException {
      // Older builds need a full restart to register the native channel.
    } on PlatformException {
      // Leave the key unset if the native configuration is unavailable.
    }
  }

  void start() {
    if (!supported || defaultTargetPlatform != TargetPlatform.iOS) return;
    _lifecycle ??= AppLifecycleListener(
      onResume: () => unawaited(_refreshIos()),
    );
    unawaited(_refreshIos());
  }

  Future<TrafficLeavePlan?> current() async {
    if (!supported) return null;
    final raw = await _channel.invokeMethod<String>('get');
    return raw == null
        ? null
        : TrafficLeavePlan.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<bool> requestPermission() async =>
      supported && (await _channel.invokeMethod<bool>('permission') ?? false);

  Future<void> schedule(TrafficLeavePlan plan) async {
    if (!supported) throw UnsupportedError('Notifications are unavailable');
    await _channel.invokeMethod<void>('schedule', jsonEncode(plan.toJson()));
  }

  Future<void> cancel() async {
    if (supported) await _channel.invokeMethod<void>('cancel');
  }

  Future<TrafficLeavePlan> estimate({
    required DirectoryRoute route,
    required int fromIndex,
    required int toIndex,
    required DateTime arrival,
    required int walkingMinutes,
    required int waitingMinutes,
    required String title,
    required String body,
  }) async {
    if (!configured) throw StateError('TomTom key missing');
    final points = route.stops
        .sublist(fromIndex, toIndex + 1)
        .map((s) => '${s.position.latitude},${s.position.longitude}')
        .join(':');
    final url = Uri.https(
      'api.tomtom.com',
      '/routing/1/calculateRoute/$points/json',
      {
        'key': _effectiveKey,
        'traffic': 'true',
        'departAt': 'now',
        'routeType': 'fastest',
        'routeRepresentation': 'summaryOnly',
      },
    );
    final seconds = await _trafficSeconds(url);
    final now = DateTime.now();
    return TrafficLeavePlan(
      from: route.stops[fromIndex].name,
      to: route.stops[toIndex].name,
      trafficUrl: url.toString(),
      title: title,
      body: body,
      arrivalAt: arrival,
      leaveAt: TrafficLeavePlan.calculateLeave(
        arrival,
        seconds,
        walkingMinutes,
        waitingMinutes,
      ),
      checkedAt: now,
      trafficSeconds: seconds,
      walkingMinutes: walkingMinutes,
      waitingMinutes: waitingMinutes,
    );
  }

  Future<int> _trafficSeconds(Uri url) async {
    if (url.scheme != 'https' || url.host != 'api.tomtom.com') {
      throw StateError('Invalid traffic URL');
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final request = await client
          .getUrl(url)
          .timeout(const Duration(seconds: 6));
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw StateError('Traffic service unavailable');
      }
      final data = jsonDecode(
        await response
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 5)),
      ) as Map<String, dynamic>;
      final routes = data['routes'] as List<dynamic>;
      final seconds = routes.first['summary']['travelTimeInSeconds'] as num;
      if (seconds <= 0) throw StateError('Invalid traffic estimate');
      return seconds.ceil();
    } finally {
      client.close(force: true);
    }
  }

  // iOS delivers the scheduled local alert while closed. Refresh its traffic
  // estimate whenever the app returns to the foreground.
  Future<void> _refreshIos() async {
    try {
      final plan = await current();
      if (plan == null ||
          !plan.arrivalAt.isAfter(DateTime.now()) ||
          !plan.leaveAt.isAfter(DateTime.now())) {
        return;
      }
      final seconds = await _trafficSeconds(Uri.parse(plan.trafficUrl));
      final latest = await current();
      if (latest?.trafficUrl != plan.trafficUrl ||
          latest?.arrivalAt != plan.arrivalAt) {
        return;
      }
      await schedule(plan.updated(seconds, DateTime.now()));
    } catch (_) {
      // Keep the last scheduled alert if the network is unavailable.
    }
  }
}
