import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sajilyatra/model/offline_map_model.dart';
import 'package:sajilyatra/repository/offline_map_repo.dart';

enum DownloadState { idle, downloading, failed }

/// The map package kept on the phone (US 6.1): download it with progress,
/// replace it with a newer one, or delete it. Tiles are saved as files
/// `<folder>/<z>/<x>/<y>.png`; the map reads them before it tries the network.
class OfflineMapStore extends ChangeNotifier {
  OfflineMapStore({this.area = MapArea.kathmanduValley, this.source, this.folder});
  static final instance = OfflineMapStore();
  static const _key = 'offline_map_package';

  final MapArea area;
  final TileSource? source; // tests pass a fake one
  final Directory? folder; // tests pass a temporary one
  TileSource get _source => source ?? TileSource.current();

  OfflinePackage? package; // null = nothing downloaded
  DownloadState state = DownloadState.idle;
  int done = 0; // tiles saved so far in this download
  int bytesSoFar = 0;
  bool _cancelled = false;

  Directory? _root; // where the finished package is
  bool get hasPackage => package != null;
  bool get isDownloading => state == DownloadState.downloading;
  int get total => area.tileCount;
  double get progress => total == 0 ? 0 : done / total;

  Future<Directory> _base() async {
    if (_root != null) return _root!;
    final dir = folder ??
        Directory('${(await getApplicationDocumentsDirectory()).path}/offline_map');
    return _root = dir;
  }

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null) return;
      final saved = OfflinePackage.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      // The files can be gone (cleared storage): then there is no package.
      final dir = await _base();
      if (await Directory('${dir.path}/pack').exists()) package = saved;
      notifyListeners();
    } catch (_) {} // unreadable record: treat as nothing downloaded
  }

  /// The saved tile, or null if it is not in the package. Synchronous because
  /// the map asks for hundreds of tiles while you pan.
  File? tileFile(int z, int x, int y) {
    final dir = _root;
    if (package == null || dir == null) return null;
    final f = File('${dir.path}/pack/$z/$x/$y.png');
    return f.existsSync() ? f : null;
  }

  /// Downloads the area. A package already on the phone stays in use until the
  /// new one is complete, so a failed update loses nothing.
  Future<void> download() async {
    if (isDownloading) return;
    final dir = await _base();
    final fresh = Directory('${dir.path}/new');
    _cancelled = false;
    state = DownloadState.downloading;
    done = 0;
    bytesSoFar = 0;
    notifyListeners();

    try {
      if (await fresh.exists()) await fresh.delete(recursive: true);
      await fresh.create(recursive: true);

      final queue = area.tiles.toList();
      var next = 0;
      var failed = false;

      Future<void> worker() async {
        while (!_cancelled && !failed) {
          if (next >= queue.length) return;
          final t = queue[next++];
          var bytes = await _source.fetch(t);
          bytes ??= await _source.fetch(t); // one retry
          if (bytes == null) {
            failed = true;
            return;
          }
          final f = File('${fresh.path}/${t.z}/${t.x}/${t.y}.png');
          await f.parent.create(recursive: true);
          await f.writeAsBytes(bytes);
          done++;
          bytesSoFar += bytes.length;
          notifyListeners();
        }
      }

      await Future.wait([for (var i = 0; i < 4; i++) worker()]);

      if (_cancelled || failed || done < queue.length) {
        if (await fresh.exists()) await fresh.delete(recursive: true);
        state = _cancelled ? DownloadState.idle : DownloadState.failed;
        notifyListeners();
        return;
      }

      // Swap the finished download in for the old package.
      final pack = Directory('${dir.path}/pack');
      if (await pack.exists()) await pack.delete(recursive: true);
      await fresh.rename(pack.path);
      package = OfflinePackage(
        areaName: area.name,
        downloadedAt: DateTime.now(),
        tileCount: done,
        bytes: bytesSoFar,
      );
      state = DownloadState.idle;
      await _saveRecord();
    } catch (_) {
      state = DownloadState.failed;
    }
    notifyListeners();
  }

  /// Stops a download in progress. Tiles saved so far are thrown away.
  void cancel() => _cancelled = true;

  /// Deletes the package from the phone.
  Future<void> delete() async {
    final dir = await _base();
    // First stop using the package (the map lets go of its tiles), then remove
    // the files. A file still held open is left for the next download to replace.
    package = null;
    state = DownloadState.idle;
    notifyListeners();
    try {
      final pack = Directory('${dir.path}/pack');
      if (await pack.exists()) await pack.delete(recursive: true);
    } catch (_) {}
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_key);
    } catch (_) {}
  }

  Future<void> _saveRecord() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(package!.toJson()));
    } catch (_) {} // not saving the record is fine: load() just finds no package
  }

  /// For the live map: saved tiles first, the network for everything else.
  TileProvider tileProvider() => OfflineFirstTileProvider(this);

  /// For the preview: saved tiles only, nothing from the network.
  TileProvider offlineOnlyProvider() => OfflineOnlyTileProvider(this);
}

/// A tile from the package if there is one, otherwise from the network.
class OfflineFirstTileProvider extends NetworkTileProvider {
  final OfflineMapStore store;
  OfflineFirstTileProvider(this.store);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final f = store.tileFile(coordinates.z, coordinates.x, coordinates.y);
    return f != null ? FileImage(f) : super.getImage(coordinates, options);
  }
}

/// Only tiles from the package; anything else is left blank.
class OfflineOnlyTileProvider extends TileProvider {
  final OfflineMapStore store;
  OfflineOnlyTileProvider(this.store);

  // A 1x1 transparent PNG for tiles that are not in the package.
  static final _blank = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final f = store.tileFile(coordinates.z, coordinates.x, coordinates.y);
    return f != null ? FileImage(f) : MemoryImage(_blank);
  }
}
