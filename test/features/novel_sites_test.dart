import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/media/media_data.dart';
import 'package:hako/features/media/text_reader.dart';

// 下面的 HTML 都是按各站页面结构自己拼的，文字是编的。

String _qidianChapter({int vip = 0, int ces = 0, int fens = 0, Object? content = '<p>　　第一段<p>　　第二段'}) {
  final data = jsonEncode(<String, Object?>{
    'pageContext': <String, Object?>{
      'pageProps': <String, Object?>{
        'pageData': <String, Object?>{
          'chapterInfo': <String, Object?>{
            'chapterId': 1,
            'vipStatus': vip,
            'freeStatus': 0,
            'cES': ces,
            'fEnS': fens,
            'content': content,
          },
        },
      },
    },
  });
  return '<html><body><div id="app"><p>页面外壳</p></div>'
      '<script id="vite-plugin-ssr_pageContext" type="application/json">$data</script></body></html>';
}

String _qqChapter({bool paid = false, String body = '<p>甲段 </p><p>乙段</p>'}) =>
    '<div class="header"><p>导航</p></div>'
    '<div id="article" class="chapter-content isTxt" style="font-size:18px;">$body</div>'
    '${paid ? '<div class="purchase"><div class="purchase-title">下载应用看后续</div></div>' : '<div class="footer"><a href="//book.qq.com/book-read/300/2">下一章</a></div>'}';

String _hongxiuChapter({int vip = 0, String paragraphs = '<p> 第一段<p> 第二段<p>请稍后...'}) =>
    '<script>g_data.chapter = { //页面章节id\n id:\'11\', //章节vip标识\n vipStatus : $vip, //上一章id\n prevId : \'0\' };</script>'
    '<div class="read-content j_readContent"><style>@font-face { font-family: f; src: ; }</style>'
    '<div class="f">$paragraphs</div><script>var x = "密文";</script></div>'
    '<div id="j_catalogListWrap"><div class="loading"><span></span><p>请稍后...</p></div></div>';

/// 落秋中文（笔趣阁系）把正文 base64 包在 script 里。
String _luoqiuChunk(String text) =>
    "<script>document.writeln(qsbs.bb('${base64.encode(utf8.encode('<p>$text</p>'))}'));</script>";

void main() {
  group('起点', () {
    const book = 'https://m.qidian.com/book/100/';

    test('目录去掉顶部的最新章节，保持目录顺序，章节名取 h2', () {
      const html = '''
<a class="_secondHeader_a" href="//m.qidian.com/chapter/100/3/"><h3>第三章 终点</h3><span>2026-12-12 更新</span></a>
<div class="y-list__item"><div>正文卷</div>
<a class="_chapterItem_a" href="//m.qidian.com/chapter/100/1/"><div><h2>第一章 起点</h2></div></a>
<a class="_chapterItem_a" href="//m.qidian.com/chapter/100/2/"><div><h2>第二章 途中</h2></div><span><i class="lock"></i></span></a>
<a class="_chapterItem_a _unPay_a" href="//m.qidian.com/chapter/100/3/"><div><h2>第三章 终点</h2></div></a>
<a href="//m.qidian.com/chapter/200/9/"><h2>别的书</h2></a>
</div>''';
      expect(chapterLinks((book, html)), <WebBook>[
        (name: '第一章 起点', url: 'https://m.qidian.com/chapter/100/1/'),
        (name: '第二章 途中', url: 'https://m.qidian.com/chapter/100/2/'),
        (name: '第三章 终点', url: 'https://m.qidian.com/chapter/100/3/'),
      ]);
      expect(directoryAddress(book), 'https://m.qidian.com/book/100/catalog/');
      expect(directoryAddress('https://m.qidian.com/book/100'), 'https://m.qidian.com/book/100/catalog/');
    });

    test('免费章节从内嵌 JSON 取正文', () {
      const url = 'https://m.qidian.com/chapter/100/1/';
      expect(publicText((url, _qidianChapter())), '第一段\n\n第二段');
      expect(publicText((url, _qidianChapter(content: '第一行\n第二行'))), '第一行\n\n第二行');
    });

    test('VIP、cES 或 fEnS 不为 0，或者没有内嵌数据时回退原站', () {
      const url = 'https://m.qidian.com/chapter/100/2/';
      for (final page in <String>[
        _qidianChapter(vip: 1),
        _qidianChapter(ces: 2),
        _qidianChapter(fens: 1),
        _qidianChapter(content: null),
        '<p>页面外壳</p>',
        '<script id="vite-plugin-ssr_pageContext" type="application/json">{坏掉的</script>',
      ]) {
        expect(
          () => publicText((url, page)),
          throwsA(isA<FormatException>().having((e) => e.message, 'message', '该章节须在原站阅读')),
        );
      }
    });
  });

  group('QQ 阅读', () {
    const book = 'https://book.qq.com/book-detail/300';

    test('目录按章节序号排好，去掉重复，章节名不带更新时间', () {
      const html = '''
<div class="book-last-chapter"><span>最新章节：</span><a href="//book.qq.com/book-read/300/10" class="last-chapter">第10章 尾声</a></div>
<ul class="book-dir">
<li><a href="//book.qq.com/book-read/300/10"><span class="name">第10章 尾声</span> <span class="updateTime">更新时间：2026-12-12</span></a><i class="lock"></i></li>
<li><a href="//book.qq.com/book-read/300/2"><span class="name">第2章 中段</span></a></li>
<li><a href="//book.qq.com/book-read/300/1"><span class="name">第1章 开端</span></a></li>
</ul>
<ul class="book-dir">
<li><a href="//book.qq.com/book-read/300/1"><span class="name">第1章 开端</span></a></li>
<li><a href="//book.qq.com/book-read/300/2"><span class="name">第2章 中段</span></a></li>
<li><a href="//book.qq.com/book-read/300/10"><span class="name">第10章 尾声</span></a></li>
</ul>
<a href="//book.qq.com/book-read/301/1">别的书</a>''';
      final rows = chapterLinks((book, html));
      expect(rows.map((r) => r.url), <String>[
        'https://book.qq.com/book-read/300/1',
        'https://book.qq.com/book-read/300/2',
        'https://book.qq.com/book-read/300/10',
      ]);
      expect(rows.map((r) => r.name), <String>['第1章 开端', '第2章 中段', '第10章 尾声']);
      expect(directoryAddress(book), 'https://book.qq.com/book-chapter/300');
    });

    test('免费章节取正文，付费章节只有试读时回退原站', () {
      const url = 'https://book.qq.com/book-read/300/1';
      expect(publicText((url, _qqChapter())), '甲段\n\n乙段');
      expect(() => publicText((url, _qqChapter(paid: true))), throwsFormatException);
      expect(() => publicText((url, _qqChapter(body: ''))), throwsFormatException);
    });
  });

  group('红袖读书和言情小说吧', () {
    test('目录按页面顺序，只收本书章节', () {
      for (final site in <String>['https://www.hongxiu.com', 'https://www.xs8.cn']) {
        final html =
            '<ul class="cf"><li data-rid="1"><a href="/chapter/500/11" target="_blank">第1章 重生</a></li>'
            '<li data-rid="2"><a href="$site/chapter/500/12" target="_blank">第2章 再会</a></li>'
            '<li><a href="/chapter/501/1">别的书</a></li><li><a href="/book/500">书页</a></li></ul>';
        expect(chapterLinks(('$site/book/500', html)), <WebBook>[
          (name: '第1章 重生', url: '$site/chapter/500/11'),
          (name: '第2章 再会', url: '$site/chapter/500/12'),
        ]);
        expect(directoryAddress('$site/book/500'), '$site/chapterlist/500');
      }
    });

    test('忽略字体样式和占位段落，只取正文', () {
      expect(publicText(('https://www.hongxiu.com/chapter/500/11', _hongxiuChapter())), '第一段\n\n第二段');
      expect(publicText(('https://www.xs8.cn/chapter/500/11', _hongxiuChapter())), '第一段\n\n第二段');
    });

    test('VIP 章节或正文里有私有区字符时回退原站', () {
      const url = 'https://www.hongxiu.com/chapter/500/12';
      expect(() => publicText((url, _hongxiuChapter(vip: 1))), throwsFormatException);
      expect(() => publicText((url, _hongxiuChapter(paragraphs: '<p>正常文字</p>'))), throwsFormatException);
      expect(() => publicText((url, _hongxiuChapter(paragraphs: '<p>请稍后...</p>'))), throwsFormatException);
    });
  });

  group('刺猬猫', () {
    test('手机版排行页解析书目，去掉分类和点击数', () {
      const html = '''
<a href="https://wap.ciweimao.com/book/100" > <img class="lazyload" src="cover.jpg" alt="星海旅人..."/> <div class="info"> <h3>星海旅人...<span class="num">133.3万点击</span></h3> <p class="author">某作者 / 科幻</p> </div> </a>
<a href="https://wap.ciweimao.com/book/101" > <b>【都市青春】</b>雨夜来客 </a>
<a href="https://wap.ciweimao.com/book/100" > <b>【科幻无限】</b>星海旅人... </a>
<a href="/book/102">风声 12万点击</a>
<a href="https://wap.ciweimao.com/rank_list?type=2">其他榜单</a>
<a href="https://www.ciweimao.com/book/103">电脑版链接</a>''';
      expect(parseBookFeed(BookFeed.cat, html), <WebBook>[
        (name: '星海旅人...', url: 'https://wap.ciweimao.com/book/100'),
        (name: '雨夜来客', url: 'https://wap.ciweimao.com/book/101'),
        (name: '风声', url: 'https://wap.ciweimao.com/book/102'),
      ]);
      // 刺猬猫没有原生阅读，点开书名打开原站网页。
      expect(nativeFeed('https://wap.ciweimao.com/book/100'), isNull);
    });

    test('只有刺猬猫的书目入口放行 404', () {
      expect(feedStatusOk(BookFeed.cat, 404), isTrue);
      expect(feedStatusOk(BookFeed.cat, 200), isTrue);
      expect(feedStatusOk(BookFeed.cat, 500), isFalse);
      for (final feed in BookFeed.values.where((f) => f != BookFeed.cat)) {
        expect(feedStatusOk(feed, 404), isFalse, reason: feed.label);
        expect(feedStatusOk(feed, 200), isTrue, reason: feed.label);
      }
      expect(feedStatusOk(BookFeed.cat, null), isFalse);
    });
  });

  test('收藏按站点归类，不区分 www、wap、m 子域', () {
    expect(feedFor('https://www.ciweimao.com/book/1'), BookFeed.cat);
    expect(feedFor('https://wap.ciweimao.com/book/1'), BookFeed.cat);
    expect(feedFor('https://m.qidian.com/book/1/'), BookFeed.qidian);
    expect(feedFor('https://www.qidian.com/book/1/'), BookFeed.qidian);
    expect(feedFor('https://book.qq.com/book-detail/1'), BookFeed.qq);
    expect(feedFor('https://www.luoqiuzw.com/book/1769/'), BookFeed.luoqiu);
    expect(feedFor('https://example.org/book/1'), isNull);
    expect(feedFor('不是网址'), isNull);
  });

  group('落秋中文', () {
    test('书目页只收本书的目录地址，封面链接和最新章节不算', () {
      const html = '''
<a href="/book/1769/" title="特种奶爸俏老婆"><img src="/img/1769.jpg" alt="特种奶爸俏老婆"></a>
<a href="/book/1769/" title="特种奶爸俏老婆">特种奶爸俏老婆</a>
<a href="/book/46971/" title="雪中悍刀行">雪中悍刀行</a>
<a href="https://example.org/book/1/">别站的书</a>''';
      expect(parseBookFeed(BookFeed.luoqiu, html), <WebBook>[
        (name: '特种奶爸俏老婆', url: 'https://www.luoqiuzw.com/book/1769/'),
        (name: '雪中悍刀行', url: 'https://www.luoqiuzw.com/book/46971/'),
      ]);
    });

    test('目录就是书页本身，章节按页面顺序取', () {
      const book = 'https://www.luoqiuzw.com/book/1769/';
      const html = '<div class="last"><a href="/book/1769/613102.html">最新章节：第三章 尾声</a></div>'
          '<a href="/book/1769/613100.html">第一章 高薪工作</a>'
          '<a href="https://www.luoqiuzw.com/book/1769/613101.html">第二章 搬家</a>'
          '<a href="/book/1769/613102.html">第三章 尾声</a>'
          '<a href="/book/46971/1.html">别的书</a>'
          '<a href="/book/1769/">目录</a>';
      expect(chapterLinks((book, html)), <WebBook>[
        (name: '第一章 高薪工作', url: 'https://www.luoqiuzw.com/book/1769/613100.html'),
        (name: '第二章 搬家', url: 'https://www.luoqiuzw.com/book/1769/613101.html'),
        (name: '第三章 尾声', url: 'https://www.luoqiuzw.com/book/1769/613102.html'),
      ]);
      expect(directoryAddress(book), book);
    });

    test('正文从 script 里的 base64 解出来，直接写进 #content 的也能读', () {
      const url = 'https://www.luoqiuzw.com/book/1769/613100.html';
      final page = '<div id="content" deep="3">${_luoqiuChunk('第一段')}${_luoqiuChunk('第二段')}</div>';
      expect(publicText((url, page)), '第一段\n\n第二段');
      expect(publicText((url, '<div id="content"><p>直接写好的段落</p></div>')), '直接写好的段落');
      expect(() => publicText((url, '<div id="content"></div>')), throwsFormatException);
    });
  });

  group('晋江文学城', () {
    test('书目在查询参数上，书页和章节都是 onebook.php', () {
      const html = '''
<a href="onebook.php?novelid=489425"><span>南海真夏</span></a>
<a href="https://www.jjwxc.net/onebook.php?novelid=489426&chapterid=1">第一章</a>
<a href="/onebook.php?novelid=abc">坏 id</a>
<a href="https://example.org/onebook.php?novelid=1">别站</a>''';
      expect(parseBookFeed(BookFeed.jjwxc, html), <WebBook>[
        (name: '南海真夏', url: 'https://www.jjwxc.net/onebook.php?novelid=489425'),
      ]);
    });

    test('目录只收本书的章节，按页面顺序，地址统一成 https', () {
      const book = 'https://www.jjwxc.net/onebook.php?novelid=489425';
      const html = '''
<div class="chapterlist"><a href="onebook.php?novelid=489425&chapterid=1"><span itemprop="headline"><div><a href="http://www.jjwxc.net/onebook.php?novelid=489425&amp;chapterid=1">Chapter. 01</a></div></span></a>
<a href="http://www.jjwxc.net/onebook.php?novelid=489425&chapterid=2">Chapter. 02</a>
<a href="/onebook.php?novelid=489425&chapterid=3">Chapter. 03</a>
<a href="/onebook.php?novelid=999999&chapterid=1">别的书</a>
</div>''';
      expect(chapterLinks((book, html)), <WebBook>[
        (name: 'Chapter. 01', url: 'https://www.jjwxc.net/onebook.php?novelid=489425&chapterid=1'),
        (name: 'Chapter. 02', url: 'https://www.jjwxc.net/onebook.php?novelid=489425&chapterid=2'),
        (name: 'Chapter. 03', url: 'https://www.jjwxc.net/onebook.php?novelid=489425&chapterid=3'),
      ]);
      expect(directoryAddress(book), book);
    });

    test('正文取 noveltext 里最长的一块，跳过书签、投诉这类零件；没有正文时回退原站', () {
      const url = 'https://www.jjwxc.net/onebook.php?novelid=489425&chapterid=1';
      final story = List<String>.generate(12, (i) => '第${i + 1}段正文内容，长度足够区分页面零件。').join('<br>');
      final page = '<div class="novelbody"><div class="noveltext ">'
          '<div>[添加书签] [推荐给朋友]</div>'
          '<div>投诉色情有害 投诉涉未成年有害</div>'
          '<div>文章收藏 为收藏文章分类 新增 取消</div>'
          '<div style="width: 100%; text-align: center;"><span>Chapter. 01</span></div>'
          '<div>$story</div>'
          '<div>插入书签</div></div></div>';
      final text = publicText((url, page));
      expect(text.split('\n\n').length, 12);
      expect(text.startsWith('第1段正文内容'), isTrue);
      expect(text.contains('投诉'), isFalse);
      expect(text.contains('收藏'), isFalse);
      expect(
        () => publicText((url, '<div class="novelbody">VIP 章节需要购买</div>')),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', '该章节须在原站阅读')),
      );
    });

    test('晋江的页面要按 GB18030 解码，书源里标了 gbk', () {
      expect(BookFeed.jjwxc.gbk, isTrue);
      expect(BookFeed.luoqiu.gbk, isFalse);
      expect(BookFeed.jjwxc.queryKey, 'novelid');
    });
  });

  group('三掌门（5200 小说网）', () {
    test('书目是多段数字目录，章节同级的 html', () {
      const html = '''
<a href="/files/article/html/51483/51483017/">《庆余年》电视剧</a>
<a href="https://www.3zm.net/files/article/html/9/9145/">斗罗大陆</a>
<a href="/files/article/html/51483/51483017/795997834.html">第一章</a>
<a href="/other/1/">别的</a>''';
      expect(parseBookFeed(BookFeed.zm, html), <WebBook>[
        (name: '《庆余年》电视剧', url: 'https://www.3zm.net/files/article/html/51483/51483017/'),
        (name: '斗罗大陆', url: 'https://www.3zm.net/files/article/html/9/9145/'),
      ]);
    });

    test('目录只收本书的章节，正文取 #content 并去掉推广行', () {
      const book = 'https://www.3zm.net/files/article/html/51483/51483017/';
      const html = '''
<a href="795997834.html">第一章 开端</a>
<a href="https://www.3zm.net/files/article/html/9/9145/1.html">别的书</a>
<a href="index.html">目录</a>''';
      expect(chapterLinks((book, html)), <WebBook>[
        (name: '第一章 开端', url: 'https://www.3zm.net/files/article/html/51483/51483017/795997834.html'),
      ]);

      const page = '<div id="content" class="showtxt"><script>app2();</script><br />'
          '就像范闲经常说的那句话一样，生活总要继续。<br /><br />'
          'https://www.3zmtxt.cc/files/article/html/51483/51483017/795997834.html<br />'
          '所以当时光迈入庆历六年，很多事情都变了。<br />'
          '<script>chaptererror();</script></div>';
      final url = 'https://www.3zm.net/files/article/html/51483/51483017/795997834.html';
      final text = publicText((url, page));
      expect(text.split('\n\n'), <String>[
        '就像范闲经常说的那句话一样，生活总要继续。',
        '所以当时光迈入庆历六年，很多事情都变了。',
      ]);
      expect(() => publicText((url, '<div id="content"></div>')), throwsFormatException);
    });

    test('镜像站和三掌门共用一套规则，正文页地址按各自域名生成', () {
      const book = 'https://www.3zmtxt.cc/files/article/html/51483/51483017/';
      const html = '<a href="795997834.html">第一章</a>';
      expect(chapterLinks((book, html)), <WebBook>[
        (name: '第一章', url: 'https://www.3zmtxt.cc/files/article/html/51483/51483017/795997834.html'),
      ]);
    });
  });

  test('支持原生阅读的站都能找到目录和正文规则，聚合搜索不含书旗', () {
    expect(
      supportedBooks.keys,
      containsAll(<BookFeed>[
        BookFeed.qidian,
        BookFeed.qq,
        BookFeed.red,
        BookFeed.yanqing,
        BookFeed.luoqiu,
        BookFeed.jjwxc,
      ]),
    );
    expect(supportedBooks.keys, isNot(contains(BookFeed.cat)));
    expect(supportedBooks.keys, isNot(contains(BookFeed.shuqi)));
    expect(searchableFeeds, hasLength(BookFeed.values.length - 1));
  });
}
