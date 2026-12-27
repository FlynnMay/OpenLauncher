import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openlauncher_domain/save/launcher_config.dart';
import 'package:openlauncher_editor/main.dart';
import 'package:openlauncher_editor/tv/tv_link.dart';
import 'package:openlauncher_editor/tv/tv_page.dart';
import 'package:openlauncher_links/host_client.dart';
import 'package:openlauncher_testing/packs.dart';
import 'package:openlauncher_testing/things.dart';

class _Tv extends HostClient {
  final files = <MediaFile>[];

  @override
  Future<int> runEdit(Map<String, Object?> edit, {int? basedOn}) async => 0;

  @override
  Future<List<MediaFile>> media() async => [...files];

  @override
  Future<void> deleteMedia(String id) async =>
      files.removeWhere((file) => file.id == id);

  @override
  Future<int> deleteUnusedMedia() async {
    final before = files.length;
    files.removeWhere((file) => !file.used);
    return before - files.length;
  }
}

MediaFile _file(String id, int bytes, {required bool used}) =>
    (id: id, url: 'http://tv/api/files/$id', bytes: bytes, used: used);

void main() {
  Future<void> pump(WidgetTester tester, _Tv tv, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...tvOverrides,
          hostClientProvider.overrideWithValue(tv),
          hostPageProvider.overrideWith(
            (ref) => Stream.value(
              HostPage(
                nodes: [
                  thing(
                    id: 'system:app/a',
                    category: appCategory,
                    label: 'Alpha',
                  ),
                ],
                config: LauncherConfig(layout: homeLayout(['system:app/a'])),
                visuals: const [],
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: EditorScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the toolbar fits a phone', (tester) async {
    await pump(tester, _Tv(), const Size(360, 800));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the media manager lists every file and deletes the unused', (
    tester,
  ) async {
    final tv = _Tv()
      ..files.addAll([
        _file('w.mp4', 3 << 20, used: true),
        _file('a.mkv', 2048, used: false),
        _file('b.mkv', 1024, used: false),
      ]);
    await pump(tester, tv, const Size(1600, 900));
    await tester.tap(find.byTooltip('Media'));
    await tester.pumpAndSettle();
    expect(find.text('3 files, 2 unused (3 KB)'), findsOneWidget);
    expect(find.text('3.0 MB'), findsOneWidget);
    expect(find.text('Unused'), findsNWidgets(2));

    await tester.tap(find.byTooltip('Delete').first);
    await tester.pumpAndSettle();
    expect(tv.files.map((file) => file.id), ['w.mp4', 'b.mkv']);
    expect(find.text('2 files, 1 unused (1 KB)'), findsOneWidget);

    await tester.tap(find.text('Delete unused'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(tv.files.single.id, 'w.mp4');
    expect(find.text('1 files, 0 unused (0 KB)'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.ancestor(
              of: find.text('Delete unused'),
              matching: find.bySubtype<FilledButton>(),
            ),
          )
          .onPressed,
      isNull,
    );
  });

  test('wallpapers travel as ids and are URLs here; pictures stay files on '
      'the host', () async {
    final picture = {
      'name': 'Films',
      'modules': {
        'variables': {
          'icon': {'value': 'host://files/picture-1.png'},
        },
      },
    };
    final api = HostClient(
      client: MockClient.streaming((request, body) async {
        if (request.url.path == '/api/events') {
          final state = {
            'nodes': [],
            'layout': homeLayout().toJson(),
            'config': {
              'overrides': {'system:app/a': picture},
              'wallpapers': ['wallpaper-2.mp4'],
              'wallpaperEvery': 5,
            },
            'visuals': [],
            'widgetProviders': [],
          };
          return http.StreamedResponse(
            Stream.value(utf8.encode('data: ${jsonEncode(state)}\n\n')),
            200,
          );
        }
        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 200);
      }),
    );
    final config = (await api.states().first).config;
    expect(config.overrides, {'system:app/a': picture});
    expect(config.pictureFiles, {'picture-1.png'});
    expect(Uri.parse(config.wallpaper!).path, '/api/files/wallpaper-2.mp4');
    expect(config.wallpaperEvery, 5);

    expect(
      HostClient.withMediaIds({
        'overrides': config.overrides,
        'wallpapers': config.wallpapers,
      }),
      {
        'overrides': {'system:app/a': picture},
        'wallpapers': ['wallpaper-2.mp4'],
      },
    );
  });
}
