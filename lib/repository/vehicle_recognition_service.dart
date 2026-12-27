import 'dart:convert';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:sajilyatra/model/bus_route_model.dart';

class VehicleRecognitionResult {
  final VehicleType? type;
  final double confidence;
  final String description;

  const VehicleRecognitionResult({
    required this.type,
    required this.confidence,
    required this.description,
  });
}

class VehicleRecognitionException implements Exception {
  final String message;
  const VehicleRecognitionException(this.message);
}

/// Sends a selected vehicle photo to the app's protected recognition proxy.
class VehicleRecognitionService {
  static const _url = String.fromEnvironment('AI_URL');
  static const _token = String.fromEnvironment('AI_TOKEN');
  static const _maxBytes = 5 * 1024 * 1024;

  Future<VehicleRecognitionResult> recognize(XFile photo) async {
    if (_url.isEmpty) {
      throw const VehicleRecognitionException(
          'Vehicle recognition is not configured yet.');
    }

    final bytes = await photo.readAsBytes();
    if (bytes.length > _maxBytes) {
      throw const VehicleRecognitionException(
          'Choose an image smaller than 5 MB.');
    }
    if (bytes.isEmpty) {
      throw const VehicleRecognitionException('The selected photo is empty.');
    }

    final mimeType = _mimeType(photo);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.postUrl(Uri.parse(_url));
      request.headers.contentType = ContentType.json;
      if (_token.isNotEmpty) request.headers.set('x-app-token', _token);
      request.add(utf8.encode(jsonEncode({
        'action': 'recognize_vehicle',
        'image': {'mimeType': mimeType, 'data': base64Encode(bytes)},
      })));

      final response = await request.close().timeout(const Duration(seconds: 45));
      final text = await response.transform(utf8.decoder).join();
      final body = jsonDecode(text) as Map<String, dynamic>;
      if (response.statusCode != 200) {
        throw VehicleRecognitionException(
            body['error'] is String
                ? body['error'] as String
                : 'Could not recognise this vehicle.');
      }

      final confidence = body['confidence'];
      if (confidence is! num || body['type'] is! String) {
        throw const VehicleRecognitionException(
            'The recognition service returned an invalid result.');
      }
      final score = confidence.toDouble().clamp(0.0, 1.0).toDouble();
      final type = switch (body['type']) {
        'bus' => VehicleType.bigBus,
        'microbus' => VehicleType.microbus,
        'tempo' => VehicleType.safaTempo,
        _ => null,
      };
      return VehicleRecognitionResult(
        type: score < 0.55 ? null : type,
        confidence: score,
        description: body['description'] is String
            ? (body['description'] as String).trim()
            : '',
      );
    } on VehicleRecognitionException {
      rethrow;
    } catch (_) {
      throw const VehicleRecognitionException(
          'Could not reach the recognition service. Please try again.');
    } finally {
      client.close();
    }
  }

  String _mimeType(XFile photo) {
    final mime = photo.mimeType?.toLowerCase();
    if (mime == 'image/png' || mime == 'image/webp') return mime!;
    if (mime == 'image/jpeg') return mime!;
    final extension = photo.name.split('.').last.toLowerCase();
    return switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
  }
}
