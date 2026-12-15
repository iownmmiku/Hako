import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/media/play/json_path.dart';
import 'package:hako/features/media/play/play_common.dart';
import 'package:hako/features/media/play/web_source.dart';

/// 记下请求，按地址返回预设内容。
class FakeFetcher implements TextFetcher {
  FakeFetcher(this.pages);

  final Map<String, String> pages;
  final List<(Uri, Map<String, String>)> requests = <(Uri, Map<String, String>)>[];

  @override
  Future<String> get(Uri url, {Map<String, String> headers = const <String, String>{}}) async {
    requests.add((url, headers));
    final page = pages[url.toString()];
    if (page == null) throw StateError('没有准备 $url');
    return page;
  }

  @override
  Future<String> post(Uri url, Object body, {Map<String, String> headers = const <String, String>{}}) =>
      get(url, headers: headers);
}

Map<String, Object?> _source(String name, Map<String, Object?> searchConfig, {String? id}) => <String, Object?>{
  'factoryId': 'web-selector',
  'version': 3,
  'id': ?id,
  'arguments': <String, Object?>{
    'name': name,
    'description': '$name 的说明',
    'iconUrl': '',
    'searchConfig': searchConfig,
    'tier': 'FALLBACK',
  },
};

void main() {
  group('订阅', () {
    test('读取订阅，跳过不认识的类型和重复的 id', () {
      final text = jsonEncode(<String, Object?>{
        'schemaVersion': 2,
        'name': '示例订阅',
        'description': '测试用',
        'mediaSources': <Object?>[
          _source('站点一', <String, Object?>{'searchUrl': 'https://one.example/search/{keyword}'}),
          _source('站点二', <String, Object?>{'searchUrl': 'https://two.example/s?wd={keyword}'}, id: 'two'),
          _source('重复', <String, Object?>{'searchUrl': 'https://dup.example/{keyword}'}, id: 'two'),
          <String, Object?>{'factoryId': 'dmhy', 'version': 1, 'arguments': <String, Object?>{}},
          _source('缺关键词', <String, Object?>{'searchUrl': 'https://bad.example/'}),
        ],
      });
      final content = parseSubscription(text);
      expect(content.name, '示例订阅');
      expect(content.description, '测试用');
      expect(content.sources.map((s) => s.id), <String>['站点一', 'two']);
      expect(content.sources.first.description, '站点一 的说明');
      expect(content.skipped, 3);
    });

    test('旧版订阅和单个导出的源也能读', () {
      final legacy = jsonEncode(<String, Object?>{
        'exportedMediaSourceDataList': <String, Object?>{
          'mediaSources': <Object?>[
            _source('旧', <String, Object?>{'searchUrl': 'https://old.example/{keyword}'}),
          ],
        },
      });
      expect(parseSubscription(legacy).sources.single.name, '旧');
      final single = jsonEncode(_source('单个', <String, Object?>{'searchUrl': 'https://one.example/{keyword}'}));
      expect(parseSubscription(single).sources.single.name, '单个');
    });

    test('工厂名少写一个连字符（webselector）也认', () {
      final text = jsonEncode(<String, Object?>{
        'exportedMediaSourceDataList': <String, Object?>{
          'mediaSources': <Object?>[
            <String, Object?>{
              'factoryId': 'webselector',
              'version': 2,
              'arguments': <String, Object?>{
                'name': '嘀嗒影视',
                'searchConfig': <String, Object?>{'searchUrl': 'https://dida.example/search?wd={keyword}'},
              },
            },
          ],
        },
      });
      final content = parseSubscription(text);
      expect(content.sources.single.name, '嘀嗒影视');
      expect(content.skipped, 0);
    });

    test('格式不对或版本太新时报错', () {
      expect(() => parseSubscription('<html>'), throwsFormatException);
      expect(() => parseSubscription('[]'), throwsFormatException);
      expect(() => parseSubscription('{"schemaVersion": 3, "mediaSources": []}'), throwsFormatException);
      expect(() => parseSubscription('{"name": "x"}'), throwsFormatException);
    });

    test('RSS 工厂（rss）单独收集，不和网页源混在一起', () {
      final text = jsonEncode(<String, Object?>{
        'schemaVersion': 2,
        'mediaSources': <Object?>[
          _source('网页站', <String, Object?>{'searchUrl': 'https://web.example/{keyword}'}),
          <String, Object?>{
            'factoryId': 'rss',
            'version': 1,
            'arguments': <String, Object?>{
              'name': '动漫花园 RSS',
              'description': 'BT 资源',
              'searchConfig': <String, Object?>{
                'searchUrl': 'https://share.dmhy.org/topics/rss/rss.xml?keyword={keyword}',
              },
            },
          },
          <String, Object?>{
            'factoryId': 'rss',
            'version': 1,
            'arguments': <String, Object?>{
              'name': '没有关键词的 RSS',
              'searchConfig': <String, Object?>{'searchUrl': 'https://bad.example/feed.xml'},
            },
          },
        ],
      });
      final content = parseSubscription(text);
      expect(content.sources.single.name, '网页站');
      expect(content.rssSources.single.name, '动漫花园 RSS');
      expect(content.skipped, 1);
      expect(
        content.rssSources.single.searchUri('孤独 摇滚').toString(),
        'https://share.dmhy.org/topics/rss/rss.xml?keyword=%E5%AD%A4%E7%8B%AC+%E6%91%87%E6%BB%9A',
      );
    });

    test('自带的订阅文件能整份读出来：2 个网页源 + 1 个 RSS', () {
      final text = File('assets/media/anime_builtin_sources.json').readAsStringSync();
      final content = parseSubscription(text);
      expect(content.name, '内置番剧源');
      expect(content.sources.map((s) => s.name), <String>['嘀嗒影视', 'MiFun']);
      expect(content.rssSources.single.name, '动漫花园 RSS');
      expect(content.skipped, 0);
      // 嘀嗒影视的搜索表单提交到 /search/-------------.html（13 个连字符），少了会 404。
      expect(content.sources.first.config.searchUrl, startsWith('https://www.didahd.xyz/search/-------------.html?wd='));
    });

    test('线路格式写成 indexgrouped（少了连字符）也按分组线路解析', () {
      final config = WebSourceConfig.fromJson(<String, Object?>{
        'searchUrl': 'https://site.example/search/{keyword}',
        'channelFormatId': 'indexgrouped',
      });
      expect(config.channelFormat, 'index-grouped');
    });

    test('没写的字段用 Animeko 的缺省值，新旧两种自动匹配开关都认', () {
      final config = WebSourceConfig.fromJson(<String, Object?>{
        'searchUrl': 'https://site.example/vod/search/{keyword}.html',
        'searchUseOnlyFirstWord': false,
        'autoMatch': <String, Object?>{'searchRemoveSpecial': false},
      });
      expect(config.subjectFormat, 'a');
      expect(config.subjectLists, 'div.video-info-header > a');
      expect(config.channelFormat, 'no-channel');
      expect(config.episodeSort, WebSourceConfig.defaultEpisodeSort);
      expect(config.onlyFirstWord, isFalse);
      expect(config.removeSpecial, isFalse);
      expect(config.filterByEpisode, isTrue);
      expect(config.baseUrl, 'https://site.example');
      expect(config.cookies, 'quality=1080');
      expect(config.requestIntervalMs, 3000);
    });

    test('播放用的请求头和嗅探规则', () {
      final config = WebSourceConfig.fromJson(<String, Object?>{
        'searchUrl': 'https://site.example/{keyword}',
        'matchVideo': <String, Object?>{
          'enableNestedUrl': false,
          'matchVideoUrl': r'(?<v>https://cdn\.example/.+\.m3u8)',
          'cookies': '',
          'addHeadersToVideo': <String, Object?>{'referer': 'https://site.example/'},
        },
      });
      expect(config.videoHeaders, <String, String>{
        'User-Agent': WebSourceConfig.defaultVideoUserAgent,
        'Referer': 'https://site.example/',
      });
      expect(config.sniffRules, <String, String>{
        'matchVideo': r'(?<v>https://cdn\.example/.+\.m3u8)',
        'userAgent': desktopUserAgent,
      });
      final withUa = WebSourceConfig.fromJson(<String, Object?>{
        'searchUrl': 'https://site.example/{keyword}',
        'userAgent': 'Custom/1.0',
      });
      expect(withUa.videoHeaders['User-Agent'], 'Custom/1.0');
      expect(withUa.sniffRules['userAgent'], 'Custom/1.0');
      expect(withUa.sniffRules['matchNested'], isNotNull);
      expect(withUa.sniffRules['cookies'], 'quality=1080');
    });
  });

  group('搜索结果', () {
    const page = '''
<div class="video-info-header"><a href="/detail/1.html" title="示例动画 第二季">示例动画 第二季 HD</a></div>
<div class="video-info-header"><a href="/detail/2.html">示例动画</a></div>
<div class="video-info-header"><a href="https://site.example/detail/3.html">别的番</a></div>
<div class="video-info-header"><a href="/detail/2.html">示例动画</a></div>
''';

    test('格式 a：名字优先取 title 属性，相对地址按基础地址补全，去重', () {
      const config = WebSourceConfig(searchUrl: 'https://site.example/search?wd={keyword}');
      final subjects = parseSubjects(config, page);
      expect(subjects.map((s) => s.name), <String>['示例动画 第二季', '示例动画', '别的番']);
      expect(subjects.map((s) => s.url), <String>[
        'https://site.example/detail/1.html',
        'https://site.example/detail/2.html',
        'https://site.example/detail/3.html',
      ]);
    });

    test('链接模板和基础地址', () {
      const config = WebSourceConfig(
        searchUrl: 'https://search.example/?q={keyword}',
        rawBaseUrl: 'https://www.example.org',
        linkTemplate: '/play/{value}/',
      );
      final subjects = parseSubjects(config, '<div class="video-info-header"><a href="42">某番</a></div>');
      expect(subjects.single.url, 'https://www.example.org/play/42/');
    });

    test('格式 indexed：名字和链接分开选，按序号配对', () {
      const config = WebSourceConfig(
        searchUrl: 'https://site.example/{keyword}',
        subjectFormat: 'indexed',
        subjectNames: '.name',
        subjectLinks: '.go',
      );
      const body = '''
<span class="name">甲番</span><a class="go" href="/a">看</a>
<span class="name"> 乙番 </span><a class="go" href="/b">看</a>
<span class="name">多出来的名字</span>''';
      expect(parseSubjects(config, body).map((s) => '${s.name}=${s.url}'), <String>[
        '甲番=https://site.example/a',
        '乙番=https://site.example/b',
      ]);
    });

    test('格式 json-path-indexed', () {
      const config = WebSourceConfig(
        searchUrl: 'https://api.example/search?kw={keyword}',
        subjectFormat: 'json-path-indexed',
        jsonNames: r'$.data.list[*].title',
        jsonLinks: r"$.data.list[*]['url','link']",
        linkTemplate: 'https://www.example/v/{value}',
      );
      final body = jsonEncode(<String, Object?>{
        'data': <String, Object?>{
          'list': <Object?>[
            <String, Object?>{'title': '一号', 'url': '1'},
            <String, Object?>{'title': '二号', 'link': '2'},
          ],
        },
      });
      expect(parseSubjects(config, body).map((s) => s.url), <String>[
        'https://www.example/v/1',
        'https://www.example/v/2',
      ]);
      expect(() => parseSubjects(config, '<html>'), throwsFormatException);
    });

    test('按和标题的接近程度排序', () {
      final ranked = rankSubjects(const <WebSubject>[
        WebSubject('无关', 'u1'),
        WebSubject('示例动画 第二季 特别篇', 'u2'),
        WebSubject('示例动画第二季', 'u3'),
        WebSubject('示例动画 第二季', 'u4'),
      ], '示例动画 第二季');
      expect(ranked.map((s) => s.url), <String>['u3', 'u4', 'u2', 'u1']);
    });

    test('搜索时只取第一个词，带上源的 UA', () async {
      const config = WebSourceConfig(searchUrl: 'https://site.example/s/{keyword}.html', userAgent: 'Custom/1.0');
      final fetch = FakeFetcher(<String, String>{
        'https://site.example/s/%E7%A4%BA%E4%BE%8B%E5%8A%A8%E7%94%BB.html': page,
      });
      final subjects = await WebSourceEngine(fetch).search(config, '示例动画 第二季');
      expect(subjects.first.name, '示例动画 第二季');
      expect(fetch.requests.single.$2['User-Agent'], 'Custom/1.0');
    });
  });

  group('剧集列表', () {
    test('index-grouped：线路名和列表配对，线路名去掉序号，集号按正则取', () {
      const config = WebSourceConfig(searchUrl: 'https://site.example/{keyword}', channelFormat: 'index-grouped');
      const body = '''
<div class="anthology-tab"><div class="swiper-wrapper"><a>线路1</a><a>备用线路2</a><a> </a></div></div>
<div class="anthology-list-box"><a href="/p/1-1.html">第01集</a><a href="/p/1-2.html">第02集</a><a href="/p/1-3.html">第12.5集</a></div>
<div class="anthology-list-box"><a href="/p/2-1.html">第1话</a><a href="p/2-2.html">特别篇</a></div>
<div class="anthology-list-box"><a href="/p/3-1.html">第1集</a></div>''';
      final channels = parseChannels(config, body);
      expect(channels.map((c) => c.name), <String>['线路', '备用线路']);
      expect(channels.first.episodes.map((e) => e.number), <double?>[1, 2, 12.5]);
      expect(channels.first.episodes.first.url, 'https://site.example/p/1-1.html');
      expect(channels.last.episodes.map((e) => e.number), <double?>[1, null]);
      expect(channels.last.episodes.last.url, 'https://site.example/p/2-2.html');
    });

    test('index-grouped：单独的链接选择器优先', () {
      const config = WebSourceConfig(
        searchUrl: 'https://site.example/{keyword}',
        channelFormat: 'index-grouped',
        channelNames: '.tabs span',
        matchChannelName: '',
        episodeLists: '.eps',
        episodesFromList: 'li',
        episodeLinksFromList: 'li > a',
        groupedEpisodeSort: '',
      );
      const body = '''
<div class="tabs"><span>高清</span></div>
<ul class="eps"><li><a href="/v/1">01</a></li><li><a href="/v/2">02</a></li></ul>''';
      final channel = parseChannels(config, body).single;
      expect(channel.name, '高清');
      expect(channel.episodes.map((e) => '${e.number}@${e.url}'), <String>[
        '1.0@https://site.example/v/1',
        '2.0@https://site.example/v/2',
      ]);
    });

    test('no-channel：只有一个列表；空列表不返回线路', () {
      const config = WebSourceConfig(searchUrl: 'https://site.example/{keyword}', episodes: '.playlist a');
      final channels = parseChannels(
        config,
        '<div class="playlist"><a href="/e/1">第一集</a><a href="/e/2">第2集</a><a href="">坏的</a><a href="/e/m">正片</a></div>',
      );
      expect(channels.single.name, '');
      expect(channels.single.episodes.map((e) => e.number), <double?>[1, 2, 1]);
      expect(parseChannels(config, '<p>空</p>'), isEmpty);
    });

    test('正则写错时报错', () {
      const config = WebSourceConfig(searchUrl: 'https://site.example/{keyword}', episodeSort: '(');
      expect(() => parseChannels(config, '<a></a>'), throwsFormatException);
    });
  });

  group('关键词和集号', () {
    test('取第一个词，跳过单字前缀，短英文词连着取', () {
      expect(searchKeyword('葬送的芙莉莲 第二季'), '葬送的芙莉莲');
      expect(searchKeyword('新 吊带袜天使'), '吊带袜天使');
      expect(searchKeyword('鹬'), '鹬');
      expect(searchKeyword('NEW GAME!!'), 'NEW GAME');
      expect(searchKeyword('MF Ghost 2nd Season'), 'MF Ghost');
      expect(searchKeyword('Code Geass 反叛的鲁路修'), 'Code');
      expect(searchKeyword('Re:Zero 第三季'), 'Re Zero');
      expect(searchKeyword('孤独摇滚！'), '孤独摇滚');
      expect(searchKeyword('葬送的芙莉莲 第二季', onlyFirstWord: false), '葬送的芙莉莲 第二季');
      expect(searchKeyword('A・B', removeSpecial: false, onlyFirstWord: false), 'A・B');
    });

    test('集号', () {
      expect(parseEpisodeNumber('01'), 1);
      expect(parseEpisodeNumber('12.5'), 12.5);
      expect(parseEpisodeNumber('第05集'), 5);
      expect(parseEpisodeNumber('第十二话'), 12);
      expect(parseEpisodeNumber('二十五'), 25);
      expect(parseEpisodeNumber('EP07'), 7);
      expect(parseEpisodeNumber('Ep.3'), 3);
      expect(parseEpisodeNumber('高清 08'), 8);
      expect(parseEpisodeNumber('正片'), 1);
      expect(parseEpisodeNumber('1080P'), 1);
      expect(parseEpisodeNumber('SP1'), isNull);
      expect(parseEpisodeNumber('OVA'), isNull);
      expect(parseEpisodeNumber('预告'), isNull);
      expect(episodeLabel(3, 'x'), '3');
      expect(episodeLabel(12.5, 'x'), '12.5');
      expect(episodeLabel(null, '特别篇'), '特别篇');
    });

    test('JSONPath', () {
      final data = <String, Object?>{
        'a': <Object?>[
          <String, Object?>{'x': 1, 'y': 2},
          <String, Object?>{'x': 3},
        ],
        'b': <String, Object?>{
          'x': 4,
          'c': <String, Object?>{'x': 5},
        },
      };
      expect(jsonPathSelect(data, r'$.a[*].x'), <Object?>[1, 3]);
      expect(jsonPathSelect(data, r"$.a[*]['y','x']"), <Object?>[2, 1, 3]);
      expect(jsonPathSelect(data, r'$.a[-1].x'), <Object?>[3]);
      expect(jsonPathSelect(data, r'$.b..x'), <Object?>[4, 5]);
      expect(jsonPathSelect(data, r'$.b.*').length, 2);
      expect(() => jsonPathSelect(data, 'a.b'), throwsFormatException);
      expect(() => jsonPathSelect(data, r'$[1'), throwsFormatException);
    });
  });
}
