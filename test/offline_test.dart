import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sajilyatra/model/bus_route_model.dart';
import 'package:sajilyatra/model/fare_data_model.dart';
import 'package:sajilyatra/model/fare_model.dart';
import 'package:sajilyatra/model/offline_map_model.dart';
import 'package:sajilyatra/model/route_directory_model.dart';
import 'package:sajilyatra/repository/fare_data_store.dart';
import 'package:sajilyatra/repository/offline_map_repo.dart';
import 'package:sajilyatra/repository/offline_map_store.dart';
import 'package:sajilyatra/repository/route_directory_repo.dart';
import 'package:sajilyatra/repository/route_directory_store.dart';
import 'package:sajilyatra/view/fare/fare_checker_screen.dart';
import 'package:sajilyatra/view/offline/offline_map_screen.dart';
import 'package:sajilyatra/view/routes/route_directory_screen.dart';

/// A tile server stand-in: every tile is 100 bytes, unless it is told to fail.
class FakeTiles implements TileSource {
  bool fail = false;
  int calls = 0;
  @override
  Future<Uint8List?> fetch(TileId tile) async {
    calls++;
    return fail ? null : Uint8List(100);
  }
}

/// A small area so a test downloads a handful of tiles, not a thousand.
const tiny = MapArea(
    name: 'Test area', south: 27.69, west: 85.31, north: 27.70, east: 85.32,
    minZoom: 12, maxZoom: 13);

class FakeRoutes implements RouteDirectorySource {
  List<DirectoryRoute>? next;
  FakeRoutes(this.next);
  @override
  Future<List<DirectoryRoute>?> fetch() async => next;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('offline map package (US 6.1)', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('offline_map_test'));
    tearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {} // Windows keeps a tile open until the widget tree is gone
    });

    test('the valley area is a sensible size', () {
      final a = MapArea.kathmanduValley;
      expect(a.tileCount, inInclusiveRange(500, 2500));
      expect(a.estimatedBytes, lessThan(60 * 1024 * 1024));
      // The centre of Kathmandu falls inside the downloaded tiles.
      expect(a.tiles.where((t) => t.z == 13).length, greaterThan(20));
    });

    test('downloading saves every tile and the package record', () async {
      final tiles = FakeTiles();
      final s = OfflineMapStore(area: tiny, source: tiles, folder: dir);
      expect(s.hasPackage, isFalse);

      await s.download();
      expect(s.hasPackage, isTrue);
      expect(s.state, DownloadState.idle);
      expect(s.done, tiny.tileCount);
      expect(s.package!.tileCount, tiny.tileCount);
      expect(s.package!.bytes, tiny.tileCount * 100);
      final first = tiny.tiles.first;
      expect(s.tileFile(first.z, first.x, first.y), isNotNull);
      expect(s.tileFile(first.z, first.x + 999, first.y), isNull);
    });

    test('progress goes up while it downloads', () async {
      final s = OfflineMapStore(area: tiny, source: FakeTiles(), folder: dir);
      final seen = <double>[];
      s.addListener(() => seen.add(s.progress));
      await s.download();
      expect(seen.any((p) => p > 0 && p < 1), isTrue);
      expect(seen.last, 1.0);
    });

    test('the package is still there after the app restarts', () async {
      await OfflineMapStore(area: tiny, source: FakeTiles(), folder: dir).download();
      final again = OfflineMapStore(area: tiny, source: FakeTiles(), folder: dir);
      expect(again.hasPackage, isFalse);
      await again.load();
      expect(again.hasPackage, isTrue);
      final t = tiny.tiles.first;
      expect(again.tileFile(t.z, t.x, t.y), isNotNull);
    });

    test('with no internet the download fails and leaves nothing behind', () async {
      final tiles = FakeTiles()..fail = true;
      final s = OfflineMapStore(area: tiny, source: tiles, folder: dir);
      await s.download();
      expect(s.state, DownloadState.failed);
      expect(s.hasPackage, isFalse);
      expect(Directory('${dir.path}/new').existsSync(), isFalse);
    });

    test('a failed update keeps the package already on the phone', () async {
      final tiles = FakeTiles();
      final s = OfflineMapStore(area: tiny, source: tiles, folder: dir);
      await s.download();
      final before = s.package!;

      tiles.fail = true;
      await s.download(); // an update that fails
      expect(s.state, DownloadState.failed);
      expect(s.package!.downloadedAt, before.downloadedAt);
      final t = tiny.tiles.first;
      expect(s.tileFile(t.z, t.x, t.y), isNotNull); // map still works
    });

    test('an update replaces the package', () async {
      final tiles = FakeTiles();
      final s = OfflineMapStore(area: tiny, source: tiles, folder: dir);
      await s.download();
      final first = s.package!.downloadedAt;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await s.download();
      expect(s.package!.downloadedAt.isAfter(first), isTrue);
      expect(s.hasPackage, isTrue);
    });

    test('delete removes the files and the record', () async {
      final s = OfflineMapStore(area: tiny, source: FakeTiles(), folder: dir);
      await s.download();
      await s.delete();
      expect(s.hasPackage, isFalse);
      final again = OfflineMapStore(area: tiny, source: FakeTiles(), folder: dir);
      await again.load();
      expect(again.hasPackage, isFalse);
    });

    testWidgets('the screen downloads, shows the package, and deletes it', (t) async {
      await t.binding.setSurfaceSize(const Size(400, 1000));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = OfflineMapStore(area: tiny, source: FakeTiles(), folder: dir);
      await t.pumpWidget(MaterialApp(home: OfflineMapScreen(store: s)));
      expect(find.byKey(const Key('size-estimate')), findsOneWidget);

      await t.runAsync(() async {
        s.download();
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await t.pump();
      expect(find.byKey(const Key('package-info')), findsOneWidget);
      expect(find.byKey(const Key('preview-map')), findsOneWidget);

      await t.tap(find.byKey(const Key('delete')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('confirm-delete')));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump();
      expect(find.byKey(const Key('size-estimate')), findsOneWidget);
      expect(s.hasPackage, isFalse);
    });

    testWidgets('a failed download says so', (t) async {
      final s = OfflineMapStore(
          area: tiny, source: FakeTiles()..fail = true, folder: dir);
      await t.pumpWidget(MaterialApp(home: OfflineMapScreen(store: s)));
      await t.runAsync(() async {
        s.download();
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await t.pump();
      expect(find.byKey(const Key('failed')), findsOneWidget);
    });
  });

  group('route directory (US 6.2)', () {
    final all = [for (final r in BusRoute.all) DirectoryRoute.fromRoute(r)];

    test('routes survive being saved and read back', () {
      final r = all.first;
      final back = DirectoryRoute.fromJson(r.toJson());
      expect(back.name, r.name);
      expect(back.type, r.type);
      expect(back.stops.map((s) => s.name), r.stops.map((s) => s.name));
      expect(back.stops.first.position, r.stops.first.position);
    });

    test('search finds a route by name, stop, operator and vehicle type', () async {
      final s = RouteDirectoryStore(source: FakeRoutes(all));
      await s.refresh();
      expect(s.search('').length, all.length);
      expect(s.search('bus 21').map((r) => r.name), ['Bus 21']);
      expect(s.search('BHAKTAPUR').every((r) => r.stops.any((x) => x.name == 'Bhaktapur')), isTrue);
      expect(s.search('sajha'), isNotEmpty);
      expect(s.search('microbus'), isNotEmpty);
      expect(s.search('nowhere at all'), isEmpty);
    });

    test('every route keeps its stops in order', () async {
      final s = RouteDirectoryStore(source: FakeRoutes(all));
      await s.refresh();
      final r = s.search('Micro 12').single;
      expect(r.stops.first.name, 'Kalanki');
      expect(r.stops.last.name, 'Koteshwor');
      expect(r.stops.length, 7);
    });

    test('the saved copy works with no connection', () async {
      await RouteDirectoryStore(source: FakeRoutes(all)).refresh();

      final offline = RouteDirectoryStore(source: FakeRoutes(null)); // unreachable
      await offline.load();
      expect(offline.routes.length, all.length);
      expect(offline.search('Kalimati'), isNotEmpty);
    });

    test('a refresh replaces the directory when the source is reachable', () async {
      final src = FakeRoutes(all);
      final s = RouteDirectoryStore(source: src);
      await s.refresh();
      final first = s.directory!.updatedAt;

      src.next = [all.first]; // the server now lists one route
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(await s.refresh(), isTrue);
      expect(s.routes.length, 1);
      expect(s.directory!.updatedAt.isAfter(first), isTrue);
    });

    test('a refresh that cannot reach the source keeps the old routes', () async {
      final src = FakeRoutes(all);
      final s = RouteDirectoryStore(source: src);
      await s.refresh();
      src.next = null;
      expect(await s.refresh(), isFalse);
      expect(s.routes.length, all.length);
    });

    testWidgets('the screen searches and shows the stop sequence', (t) async {
      await t.binding.setSurfaceSize(const Size(400, 1000));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = RouteDirectoryStore(source: FakeRoutes(all));
      await t.runAsync(() => s.refresh());
      await t.pumpWidget(MaterialApp(home: RouteDirectoryScreen(store: s)));
      expect(find.byKey(const Key('route-Bus 21')), findsOneWidget);
      expect(find.byKey(const Key('directory-updated')), findsOneWidget);

      await t.enterText(find.byKey(const Key('route-search')), 'bhaktapur');
      await t.pump();
      expect(find.byKey(const Key('route-Bus 21')), findsNothing);
      expect(find.byKey(const Key('route-Micro 5')), findsOneWidget);

      await t.tap(find.byKey(const Key('route-Micro 5')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('stop-Micro 5-0')), findsOneWidget);
      expect(find.text('Bhaktapur'), findsWidgets);

      await t.enterText(find.byKey(const Key('route-search')), 'zzz');
      await t.pump();
      expect(find.byKey(const Key('no-match')), findsOneWidget);
    });

    testWidgets('refresh with no connection tells the user', (t) async {
      final s = RouteDirectoryStore(source: FakeRoutes(null));
      await t.pumpWidget(MaterialApp(home: RouteDirectoryScreen(store: s)));
      await t.tap(find.byKey(const Key('refresh-routes')));
      await t.pump();
      await t.pump();
      expect(find.textContaining('Could not refresh'), findsOneWidget);
    });
  });

  group('offline fares (US 6.3)', () {
    test('the offline fare matches the online fare for every trip', () {
      final snap = FareSnapshot.bundled();
      for (final r in BusRoute.all) {
        for (var a = 0; a < r.stops.length; a++) {
          for (var b = 0; b < r.stops.length; b++) {
            if (a == b) continue;
            for (final c in [null, ...Concession.values]) {
              final online = calculateFare(r, a, b, concession: c);
              final offline = snap.quote(r, a, b, concession: c);
              expect(offline.payable, online.payable, reason: '${r.vehicleName} $a-$b $c');
              expect(offline.fullFare, online.fullFare);
              expect(offline.km, closeTo(online.km, 1e-9));
            }
          }
        }
      }
    });

    test('the saved copy gives the same fares after a round trip', () {
      final snap = FareSnapshot.fromJson(FareSnapshot.bundled().toJson());
      expect(snap.slabs.last.isLast, isTrue);
      expect(snap.slabs.length, valleySlabs.length);
      final r = BusRoute.kalankiRatnapark;
      expect(snap.quote(r, 0, r.stops.length - 1, concession: Concession.senior).payable,
          calculateFare(r, 0, r.stops.length - 1, concession: Concession.senior).payable);
    });

    test('concessions work with no connection', () {
      final r = BusRoute.kalankiKoteshwor;
      final q = FareSnapshot.bundled().quote(r, 0, 6, concession: Concession.student);
      expect(q.payable, lessThan(q.fullFare));
    });

    test('the data is saved on the phone and says when it was updated', () async {
      final s = FareDataStore();
      await s.load();
      expect(s.snapshot.updatedOn, fareNoticeDate);
      final p = await SharedPreferences.getInstance();
      expect(p.getString('fare_snapshot'), isNotNull);

      // A second launch reads the saved copy back.
      final again = FareDataStore();
      await again.load();
      expect(again.snapshot.updatedOn, fareNoticeDate);
      expect(again.snapshot.savedAt, s.snapshot.savedAt);
    });

    test('data saved for an older fare notice is replaced', () async {
      final old = FareSnapshot(
          updatedOn: '1 January 2020',
          savedAt: DateTime(2020),
          slabs: const [FareSlab(double.infinity, 1)],
          stops: const {});
      SharedPreferences.setMockInitialValues({
        'fare_snapshot': jsonEncode(old.toJson()),
      });
      final s = FareDataStore();
      await s.load();
      expect(s.snapshot.updatedOn, fareNoticeDate);
      expect(s.snapshot.slabs.length, valleySlabs.length);
    });

    testWidgets('the fare checker shows that it works offline and the data date', (t) async {
      await t.pumpWidget(const MaterialApp(home: FareCheckerScreen(isGuest: true)));
      await t.scrollUntilVisible(find.byKey(const Key('offline-note')), 300,
          scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('Works without internet'), findsOneWidget);
      expect(find.textContaining(fareNoticeDate), findsOneWidget);
    });
  });
}
