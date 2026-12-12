import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/source/api/manga_source.dart';
import 'package:mangaflow/source/api/models.dart';
import 'package:mangaflow/source/api/source_spec.dart';

void main() {
  group('宽容解析', () {
    test('漫画：缺 id 报错，其他字段类型不对时当作没有', () {
      expect(() => SourceComic.fromJson(<String, Object?>{'title': 'x'}), throwsA(isA<SourceDataException>()));
      final comic = SourceComic.fromJson(<String, Object?>{
        'id': 42,
        'title': null,
        'author': '某人',
        'tags': <Object?>['a', '', 3, null],
        'score': '8.5',
        'cover': <String, Object?>{},
      });
      expect(comic.id, '42');
      expect(comic.title, '42');
      expect(comic.subtitle, '某人');
      expect(comic.tags, <String>['a', '3']);
      expect(comic.score, 8.5);
      expect(comic.cover, isNull);
    });

    test('列表页：数组等价于只有一页，坏条目被跳过', () {
      final page = ComicListPage.fromJson(<Object?>[
        <String, Object?>{'id': 'a', 'title': 'A'},
        'garbage',
        <String, Object?>{'title': '没有 id'},
      ]);
      expect(page.comics.map((c) => c.id), <String>['a']);
      expect(page.maxPage, 1);
      expect(page.hasNextAfter(1), false);

      final unknown = ComicListPage.fromJson(<String, Object?>{
        'comics': <Object?>[
          <String, Object?>{'id': 'a'},
        ],
      });
      expect(unknown.maxPage, isNull);
      expect(unknown.hasNextAfter(5), true);
      expect(const ComicListPage(comics: <SourceComic>[]).hasNextAfter(1), false);
    });

    test('详情：标签可以分组也可以不分组，日期支持多种写法，章节坏了跳过', () {
      final details = SourceComicDetails.fromJson(<String, Object?>{
        'title': '标题',
        'author': '甲',
        'tags': <Object?>['冒险'],
        'updateTime': 1700000000,
        'readable': false,
        'info': <String, Object?>{'年份': 2020, '空': null},
        'chapters': <Object?>[
          <String, Object?>{'id': 'c1', 'name': '第一话', 'chapter': '1', 'date': '2024-01-02T00:00:00Z'},
          <String, Object?>{'title': '缺 id'},
          <String, Object?>{'id': 'c2', 'uploadTime': 1700000000000, 'pages': '20'},
        ],
      }, id: 'x');
      expect(details.id, 'x');
      expect(details.authors, <String>['甲']);
      expect(details.tags, <String, List<String>>{'': <String>['冒险']});
      expect(details.updatedAt, DateTime.fromMillisecondsSinceEpoch(1700000000000, isUtc: true));
      expect(details.readable, false);
      expect(details.info.single.key, '年份');
      expect(details.chapters.map((c) => c.id), <String>['c1', 'c2']);
      expect(details.chapters.first.number, 1);
      expect(details.chapters.first.publishedAt, DateTime.utc(2024, 1, 2));
      expect(details.chapters.last.pageCount, 20);

      final grouped = SourceComicDetails.fromJson(<String, Object?>{
        'tags': <String, Object?>{
          '类型': <Object?>['A', 'B'],
          '空组': <Object?>[],
        },
      }, id: 'y');
      expect(grouped.tags, <String, List<String>>{'类型': <String>['A', 'B']});
    });

    test('图片：可以是字符串；请求头的值统一转成字符串', () {
      final pages = SourcePage.listFromJson(<Object?>[
        'https://a/0.jpg',
        <String, Object?>{
          'url': 'https://a/1.jpg',
          'headers': <String, Object?>{'referer': 'https://a/', 'x-n': 1, 'drop': null},
        },
      ]);
      expect(pages[0].index, 0);
      expect(pages[0].url, 'https://a/0.jpg');
      expect(pages[1].index, 1);
      expect(pages[1].headers, <String, String>{'referer': 'https://a/', 'x-n': '1'});
      expect(() => SourcePage.listFromJson('x'), throwsA(isA<SourceDataException>()));
      expect(
        () => SourcePage.listFromJson(<Object?>[<String, Object?>{'index': 0}]),
        throwsA(isA<SourceDataException>()),
      );
    });

    test('toJson 往返', () {
      const chapter = SourceChapter(id: 'c', title: 't', number: 2.5, language: 'zh');
      final back = SourceChapter.fromJson(chapter.toJson());
      expect(back.number, 2.5);
      expect(back.language, 'zh');
      expect(back.readableInApp, true);
    });

    test('追踪模型', () {
      final candidate = TrackCandidate.fromJson(<String, Object?>{'id': 12, 'title': '书', 'cover': ''});
      expect(candidate.id, '12');
      expect(candidate.cover, isNull);
      expect(() => TrackCandidate.fromJson(<String, Object?>{'title': 'x'}), throwsA(isA<SourceDataException>()));
      final state = RemoteTrackState.fromJson(<String, Object?>{'status': 3, 'progress': '12', 'score': 8.0});
      expect(state.status, 3);
      expect(state.progress, 12);
      expect(state.score, 8);
      expect(state.toJson(), <String, Object?>{'status': 3, 'progress': 12, 'score': 8});
    });
  });

  group('SourceSpec', () {
    test('从 describe 的结果解析出界面需要的信息', () {
      final spec = SourceSpec.fromJson(<String, Object?>{
        'explore': <Object?>[
          <String, Object?>{'index': 0, 'title': '最近更新', 'hasLoad': true},
          <String, Object?>{'index': 1, 'title': '坏的', 'hasLoad': false},
        ],
        'search': <String, Object?>{
          'hasLoad': true,
          'optionList': <Object?>[
            <String, Object?>{'type': 'select', 'label': '排序', 'options': <Object?>['hot-热门', 'new-最新']},
            <String, Object?>{
              'type': 'multi-select',
              'label': '标签',
              'options': <Object?>['a', 'b'],
              'default': <Object?>['a', 'b'],
            },
          ],
        },
        'comic': <String, Object?>{'loadInfo': true, 'loadPages': true},
        'settings': <String, Object?>{
          'lang': <String, Object?>{
            'title': '语言',
            'type': 'select',
            'options': <Object?>[
              <String, Object?>{'value': 'zh', 'text': '中文'},
            ],
          },
          'saver': <String, Object?>{'title': '省流', 'type': 'switch'},
          'name': <String, Object?>{'title': '昵称', 'type': 'input', 'default': '无名'},
        },
        'login': <String, Object?>{
          'loginWithCookies': <String, Object?>{'fields': <Object?>['token'], 'hasValidate': true},
          'registerWebsite': 'https://x/register',
        },
        'tracking': <String, Object?>{
          'statuses': <Object?>[
            <String, Object?>{'value': 1, 'text': '想读'},
            <String, Object?>{'value': 'bad'},
          ],
        },
      });
      expect(spec.explore.map((p) => p.title), <String>['最近更新']);
      expect(spec.canSearch, true);
      expect(spec.searchOptions![0].choices.map((c) => c.text), <String>['热门', '最新']);
      expect(spec.searchOptions![0].defaultValue, 'hot');
      expect(spec.searchOptions![1].isMulti, true);
      expect(spec.searchOptions![1].defaultValue, 'a,b');
      expect(spec.canLoadInfo, true);
      expect(spec.hasResolvePage, false);
      expect(spec.categoryOptions, isNull);
      expect(spec.canLogin, true);
      expect(spec.cookieLoginFields, <String>['token']);
      expect(spec.registerWebsite, 'https://x/register');
      expect(spec.canTrack, true);
      expect(spec.trackStatuses!.single.text, '想读');
      expect(spec.defaultConfig, <String, Object?>{'lang': 'zh', 'saver': false, 'name': '无名'});
    });

    test('空的 describe 结果表示什么都不支持', () {
      final spec = SourceSpec.fromJson(const <String, Object?>{});
      expect(spec.explore, isEmpty);
      expect(spec.canSearch, false);
      expect(spec.canTrack, false);
      expect(spec.canLogin, false);
    });
  });
}
