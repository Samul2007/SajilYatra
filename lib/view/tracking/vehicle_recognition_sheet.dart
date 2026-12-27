import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sajilyatra/constants/app_colors.dart';
import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/repository/vehicle_recognition_service.dart';

class VehicleRecognitionSheet extends StatefulWidget {
  const VehicleRecognitionSheet({super.key});

  @override
  State<VehicleRecognitionSheet> createState() =>
      _VehicleRecognitionSheetState();
}

class _VehicleRecognitionSheetState extends State<VehicleRecognitionSheet> {
  final _picker = ImagePicker();
  final _service = VehicleRecognitionService();
  XFile? _photo;
  Uint8List? _preview;
  VehicleRecognitionResult? _result;
  String? _error;
  bool _busy = false;

  Future<void> _pick(ImageSource source) async {
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final photo = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (photo == null) return;
      final preview = await photo.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = photo;
        _preview = preview;
      });
      final result = await _service.recognize(photo);
      if (mounted) setState(() => _result = result);
    } on VehicleRecognitionException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.tr('Could not open the photo picker.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            20, 14, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: kMuted.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(context.tr('Recognise a vehicle'),
                style: const TextStyle(
                    color: kText, fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              context.tr(
                  'Choose a photo or take one to identify the vehicle type.'),
              style: const TextStyle(color: kMuted),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr(
                  'Your photo is sent to the recognition service for analysis. This app does not save it.'),
              style: const TextStyle(color: kMuted, fontSize: 12, height: 1.35),
            ),
            if (_preview != null) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(
                  _preview!,
                  height: 190,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(
                      height: 100,
                      child: Icon(Icons.broken_image_outlined, color: kMuted)),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(context.tr('Take photo')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kText,
                      side: const BorderSide(color: kBorder),
                      minimumSize: const Size.fromHeight(46),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(context.tr('Choose photo')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kText,
                      side: const BorderSide(color: kBorder),
                      minimumSize: const Size.fromHeight(46),
                    ),
                  ),
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(color: kAccent),
              const SizedBox(height: 8),
              Text(context.tr('Recognising vehicle...'),
                  style: const TextStyle(color: kMuted)),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            ],
            if (result != null) ...[
              const SizedBox(height: 16),
              _resultCard(context, result),
            ],
          ],
        ),
      ),
    );
  }

  Widget _resultCard(BuildContext context, VehicleRecognitionResult result) {
    final type = result.type;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                type == null
                    ? Icons.help_outline
                    : Icons.directions_bus_filled_outlined,
                color: kAccent,
                size: 28,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.tr(type?.label ?? 'Vehicle not recognised'),
                  style: const TextStyle(
                      color: kText, fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${context.tr('Confidence')}: ${(result.confidence * 100).round()}%',
            style: const TextStyle(color: kMuted),
          ),
          if (result.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(result.description, style: const TextStyle(color: kMuted)),
          ],
          const SizedBox(height: 8),
          Text(
            context.tr('Check the result before using it for a decision.'),
            style: const TextStyle(color: kMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
