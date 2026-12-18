import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:sajilyatra/constants/app_colors.dart';
import 'package:sajilyatra/l10n/app_language.dart';
import 'package:sajilyatra/l10n/language_toggle.dart';
import 'package:sajilyatra/model/offline_map_model.dart';
import 'package:sajilyatra/repository/offline_map_store.dart';

/// "Offline map": download the Kathmandu Valley map to the phone, see how big
/// it is and how far the download has got, update it or delete it, and check
/// that it draws with no connection (US 6.1). Open to guests.
class OfflineMapScreen extends StatelessWidget {
  final OfflineMapStore? store; // tests pass their own
  const OfflineMapScreen({super.key, this.store});

  String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _confirmDelete(BuildContext context, OfflineMapStore s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Delete offline map?')),
        content: Text(context.tr(
            'The map will be removed from this phone. You can download it again later.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('Cancel'))),
          TextButton(
              key: const Key('confirm-delete'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.tr('Delete'))),
        ],
      ),
    );
    if (yes == true) await s.delete();
  }

  @override
  Widget build(BuildContext context) {
    final s = store ?? OfflineMapStore.instance;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: kText,
        elevation: 0,
        title: Text(context.tr('Offline map'),
            style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: const [LanguageToggle()],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: s,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              _statusCard(context, s),
              const SizedBox(height: 16),
              if (s.hasPackage) _preview(context, s),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusCard(BuildContext context, OfflineMapStore s) {
    final a = s.area;
    final pkg = s.package;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kBorder, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.map_outlined, color: kViolet),
            const SizedBox(width: 10),
            Expanded(
              child: Text(context.tr(a.name),
                  style: const TextStyle(
                      color: kText, fontSize: 18, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 8),
          if (s.isDownloading) ...[
            LinearProgressIndicator(
                key: const Key('progress'),
                value: s.progress,
                color: kViolet,
                backgroundColor: kBorder),
            const SizedBox(height: 8),
            Text(
                context.tr('Downloading {}% ({} of {})', [
                  (s.progress * 100).round(),
                  formatBytes(s.bytesSoFar),
                  formatBytes(a.estimatedBytes),
                ]),
                key: const Key('progress-text'),
                style: const TextStyle(color: kMuted)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: const Key('cancel'),
                onPressed: s.cancel,
                child: Text(context.tr('Cancel download')),
              ),
            ),
          ] else if (pkg != null) ...[
            Text(
                context.tr('Downloaded {} · {}',
                    [_date(pkg.downloadedAt), formatBytes(pkg.bytes)]),
                key: const Key('package-info'),
                style: const TextStyle(color: kMuted)),
            const SizedBox(height: 4),
            Text(context.tr('The map works without internet.'),
                style: const TextStyle(color: kMuted)),
            if (s.state == DownloadState.failed) _failed(context),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: ElevatedButton.icon(
                  key: const Key('update'),
                  onPressed: s.download,
                  icon: const Icon(Icons.refresh),
                  label: Text(context.tr('Update')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('delete'),
                  onPressed: () => _confirmDelete(context, s),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(context.tr('Delete')),
                ),
              ),
            ]),
          ] else ...[
            Text(
                context.tr('About {} map tiles, roughly {}.',
                    [a.tileCount, formatBytes(a.estimatedBytes)]),
                key: const Key('size-estimate'),
                style: const TextStyle(color: kMuted)),
            const SizedBox(height: 4),
            Text(
                context.tr(
                    'Download on Wi-Fi if you can. Once saved, the map needs no mobile data.'),
                style: const TextStyle(color: kMuted)),
            if (s.state == DownloadState.failed) _failed(context),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                key: const Key('download'),
                onPressed: s.download,
                icon: const Icon(Icons.download),
                label: Text(context.tr('Download map')),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _failed(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
            context.tr(
                'The download did not finish. Check your connection and try again.'),
            key: const Key('failed'),
            style: TextStyle(color: Colors.red.shade700)),
      );

  /// The saved tiles only, so what you see here works with no connection.
  Widget _preview(BuildContext context, OfflineMapStore s) {
    final a = s.area;
    final bounds = LatLngBounds(LatLng(a.south, a.west), LatLng(a.north, a.east));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('Preview (saved tiles only)'),
            style: const TextStyle(
                color: kText, fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 300,
            child: FlutterMap(
              key: const Key('preview-map'),
              options: MapOptions(
                initialCenter: bounds.center,
                initialZoom: 13,
                minZoom: a.minZoom.toDouble(),
                maxZoom: a.maxZoom.toDouble(),
                cameraConstraint: CameraConstraint.contain(bounds: bounds),
              ),
              children: [
                TileLayer(
                  urlTemplate: tileUrlTemplate,
                  userAgentPackageName: tileUserAgent,
                  tileProvider: s.offlineOnlyProvider(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
