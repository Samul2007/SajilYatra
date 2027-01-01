import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/model/fare_model.dart';

/// One line of the chat. [fromUser] false = the assistant's answer.
class ChatMessage {
  final String text;
  final bool fromUser;
  final bool isError;
  const ChatMessage(this.text, {required this.fromUser, this.isError = false});
}

/// Talks to the SajilYatra AI "waiter" (a Cloudflare Worker) which holds the
/// Gemini key. The address and password come from `ai_secrets.json`, passed
/// with `--dart-define-from-file=ai_secrets.json` (that file is git-ignored).
class AiAssistantService {
  static const _url = String.fromEnvironment('AI_URL');
  static const _token = String.fromEnvironment('AI_TOKEN');
  static String _localUrl = '';
  static String _localToken = '';
  static String get _endpoint => _url.isNotEmpty ? _url : _localUrl;
  static String get _credential => _url.isNotEmpty ? _token : _localToken;

  /// Android Studio builds can read the ignored local worker configuration.
  static Future<void> loadConfiguration() async {
    if (_url.isNotEmpty || kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final config = await const MethodChannel('sajilyatra/local_config')
          .invokeMapMethod<String, String>('aiConfig');
      final url = config?['url'] ?? '';
      if (Uri.tryParse(url)?.scheme == 'https') {
        _localUrl = url;
        _localToken = config?['token'] ?? '';
      }
    } on MissingPluginException {
      // Other platforms can use --dart-define-from-file.
    } on PlatformException {
      // Leave the assistant unconfigured if local settings are unavailable.
    }
  }

  /// Tests pass their own sender instead of the internet.
  final Future<String> Function(Map<String, dynamic> body)? sender;
  AiAssistantService({this.sender});

  bool get isConfigured => sender != null || _endpoint.isNotEmpty;

  /// Asks the AI. Throws [AssistantException] with a message fit to show.
  Future<String> ask(List<ChatMessage> history, {required bool nepali}) async {
    final body = {
      'messages': [
        for (final m in history.where((m) => !m.isError))
          {'role': m.fromUser ? 'user' : 'model', 'text': m.text},
      ],
      'context': buildAssistantContext(),
      'lang': nepali ? 'ne' : 'en',
    };
    try {
      if (sender != null) return await sender!(body);
      return await _post(body);
    } on AssistantException {
      rethrow;
    } catch (_) {
      throw const AssistantException('No connection. Please try again.');
    }
  }

  Future<String> _post(Map<String, dynamic> body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(Uri.parse(_endpoint));
      req.headers.contentType = ContentType.json;
      if (_credential.isNotEmpty) req.headers.set('x-app-token', _credential);
      req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close().timeout(const Duration(seconds: 40));
      final text = await res.transform(utf8.decoder).join();
      final data = jsonDecode(text) as Map<String, dynamic>;
      if (res.statusCode == 200 && data['reply'] is String) {
        return data['reply'] as String;
      }
      throw AssistantException(data['error'] is String
          ? data['error'] as String
          : 'The assistant is not available right now.');
    } finally {
      client.close();
    }
  }
}

class AssistantException implements Exception {
  final String message;
  const AssistantException(this.message);
}

/// The facts the AI may use: every route with its stops, and the fare table.
/// Kept short so it stays well inside the free limits.
String buildAssistantContext({List<BusRoute>? routes}) {
  final b = StringBuffer('ROUTES (name, vehicle, from -> to, stops in order; '
      'every vehicle also runs the way back):\n');
  for (final r in routes ?? BusRoute.all) {
    b.writeln('- ${r.vehicleName}, ${r.type.label}, ${r.from} -> ${r.to}: '
        '${r.stops.map((s) => s.name).join(', ')}');
  }
  b.writeln('\nFARES (NPR, by distance):');
  var from = 0.0;
  for (final s in valleySlabs) {
    b.writeln(s.isLast
        ? '- over ${from.toInt()} km: Rs ${s.fare}'
        : '- up to ${s.upToKm.toInt()} km: Rs ${s.fare}');
    if (!s.isLast) from = s.upToKm;
  }
  b.writeln('\nDISCOUNTS:');
  for (final c in Concession.values) {
    b.writeln('- ${c.label}: ${(c.rate * 100).round()}% off. ${c.rule}');
  }
  return b.toString();
}
