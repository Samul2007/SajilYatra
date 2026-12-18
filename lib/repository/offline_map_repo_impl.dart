import 'dart:io';
import 'dart:typed_data';

import 'package:sajilyatra/model/offline_map_model.dart';
import 'package:sajilyatra/repository/offline_map_repo.dart';

/// Downloads tiles over HTTP from [tileUrlTemplate].
class HttpTileSource implements TileSource {
  final _client = HttpClient()
    ..userAgent = tileUserAgent
    ..connectionTimeout = const Duration(seconds: 10);

  @override
  Future<Uint8List?> fetch(TileId tile) async {
    try {
      final req = await _client.getUrl(Uri.parse(tile.url()));
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        await res.drain<void>();
        return null;
      }
      final b = BytesBuilder(copy: false);
      await for (final chunk in res) {
        b.add(chunk);
      }
      return b.takeBytes();
    } catch (_) {
      return null;
    }
  }
}
