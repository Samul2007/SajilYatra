import 'dart:typed_data';
import 'package:sajilyatra/model/offline_map_model.dart';
import 'package:sajilyatra/repository/offline_map_repo_impl.dart';

/// Gets one map tile from a server (US 6.1). Returns null when it cannot
/// (no internet, server error); the download then retries or gives up.
abstract class TileSource {
  Future<Uint8List?> fetch(TileId tile);

  static TileSource current() => HttpTileSource();
}
