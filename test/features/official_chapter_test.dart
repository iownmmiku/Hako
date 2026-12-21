import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/app/providers.dart';
import 'package:hako/core/database/app_db.dart';
import 'package:hako/core/platform/system_bridge.dart';
import 'package:hako/features/comic/chapter_logic.dart';
import 'package:hako/features/comic/comic_page.dart';
import 'package:hako/features/library/library_providers.dart';
import 'package:hako/features/tracking/tracking_service.dart';
import 'package:hako/source/api/models.dart';
import 'package:hako/source/loader/manifest.dart';
import 'package:hako/source/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/rows.dart';

class _Bridge extends SystemBridge {
  final List<String> opened = <String>[];

  @override
  Future<bool> openUrl(String url) async {
    opened.add(url);
    return true;
  }
}

void main() {
  test('officialChapterUrl：只认 http(s) 外链，已下载的照常在应用里看', () {
    Chapter chapter(String? url, {String state = 'none'}) =>
        chapterRow('1', externalUrl: url, downloadState: state);
    expect(officialChapterUrl(chapter(null)), isNull);
    expect(officialChapterUrl(chapter('https://example.com/1')), 'https://example.com/1');
    expect(officialChapterUrl(chapter('http://example.com/1')), 'http://example.com/1');
    expect(officialChapterUrl(chapter('https://example.com/1', state: 'downloaded')), isNull);
    for (final bad in <String>['intent://scan#Intent;end', 'file:///sdcard/a', 'javascript:alert(1)', 'https://', '']) {
      expect(officialChapterUrl(chapter(bad)), isNull, reason: bad);
    }
  });

  testWidgets('点只能在官网看的章节会打开浏览器，不进阅读器', (tester) async {
    final bridge = _Bridge();
    const url = 'https://www.example.com/comic/2.html';
    final comic = comicRow('c1', title: '测试漫画', totalCount: 2, unreadCount: 2);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          systemBridgeProvider.overrideWithValue(bridge),
          comicDetailsProvider.overrideWith(
            (ref, key) async => const SourceComicDetails(id: 'c1', title: '测试漫画'),
          ),
          libraryComicProvider.overrideWith((ref, key) => Stream<LibraryComic?>.value(comic)),
          chaptersProvider.overrideWith(
            (ref, key) => Stream<List<Chapter>>.value(<Chapter>[
              chapterRow('1'),
              chapterRow('2', position: 1, externalUrl: url),
            ]),
          ),
          comicTracksProvider.overrideWith((ref, key) => Stream<List<TrackItem>>.value(const <TrackItem>[])),
          enabledSourcesProvider.overrideWith((ref) => const AsyncData<List<SourceManifest>>(<SourceManifest>[])),
        ],
        child: const MaterialApp(home: ComicPage(sourceId: 'fake', comicId: 'c1')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.open_in_new), findsOneWidget);
    await tester.ensureVisible(find.text('第 2 话'));
    await tester.tap(find.text('第 2 话'));
    await tester.pump();
    expect(bridge.opened, <String>[url]);
    expect(find.textContaining('到官网看'), findsWidgets);
    expect(find.byType(ComicPage), findsOneWidget);
  });
}
