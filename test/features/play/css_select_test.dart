import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/media/play/css_select.dart';
import 'package:html/parser.dart' as html;

void main() {
  final doc = html.parse('''
<html><body>
  <div id="main" class="box wide">
    <ul class="list">
      <li class="item"><a href="/a" title="甲">A 链接</a></li>
      <li class="item hot"><a href="/b">B</a><span>新</span></li>
      <li class="item"><a href="/c" data-ep="3">第 3 集</a></li>
      <li class="item"><b>空</b></li>
    </ul>
    <p lang="zh-CN">  一段
      文字 <em>强调</em></p>
    <p>第二段</p>
  </div>
  <div class="box"><a href="/x">外面</a></div>
</body></html>
''');

  List<String> texts(String selector) => cssSelect(doc, selector).map(elementText).toList();

  test('基本选择器和组合符', () {
    expect(texts('#main .list > li.hot a'), <String>['B']);
    expect(texts('div.box.wide > ul a'), <String>['A 链接', 'B', '第 3 集']);
    expect(texts('li.hot + li a'), <String>['第 3 集']);
    expect(texts('li.item:first-child ~ li b'), <String>['空']);
    expect(texts('.box a, p em'), <String>['A 链接', 'B', '第 3 集', '强调', '外面']);
    expect(texts('*[data-ep]'), <String>['第 3 集']);
  });

  test('属性选择器，包括 jsoup 的正则和前缀写法', () {
    expect(texts('a[href=/b]'), <String>['B']);
    expect(texts('a[href^="/"][title]'), <String>['A 链接']);
    expect(texts(r'a[href$=c]'), <String>['第 3 集']);
    expect(texts('a[href*=x]'), <String>['外面']);
    expect(texts('p[lang|=zh]').single, '一段 文字 强调');
    expect(texts(r'a[href~=^/[ab]$]'), <String>['A 链接', 'B']);
    expect(texts('a[^data-]'), <String>['第 3 集']);
  });

  test('序号类伪类', () {
    expect(texts('.list > li:nth-child(2) a'), <String>['B']);
    expect(texts('.list > li:nth-child(odd) a'), <String>['A 链接', '第 3 集']);
    expect(texts('.list > li:nth-child(-n+2) a'), <String>['A 链接', 'B']);
    expect(texts('.list > li:nth-last-child(2) a'), <String>['第 3 集']);
    expect(texts('#main > p:nth-of-type(2)'), <String>['第二段']);
    expect(texts('#main > p:first-of-type em'), <String>['强调']);
    expect(texts('.list > li:last-child'), <String>['空']);
    // jsoup 的 :eq/:lt/:gt 按兄弟元素里的位置（从 0 开始）。
    expect(texts('.list > li:eq(0) a'), <String>['A 链接']);
    expect(texts('.list > li:lt(2) a'), <String>['A 链接', 'B']);
    expect(texts('.list > li:gt(1) a'), <String>['第 3 集']);
  });

  test('not、has、contains、matches', () {
    expect(texts('.list > li:not(.hot) > a'), <String>['A 链接', '第 3 集']);
    expect(texts('li:has(span) a'), <String>['B']);
    expect(texts('li:has(> b)'), <String>['空']);
    expect(texts('li:contains(第 3) a'), <String>['第 3 集']);
    expect(texts('p:containsOwn(一段)').length, 1);
    expect(texts('p:containsOwn(强调)'), isEmpty);
    expect(texts(r'a:matches(^第\s*\d+\s*集$)'), <String>['第 3 集']);
    expect(texts('div:is(#main) > p:matchesOwn(二)'), <String>['第二段']);
  });

  test('只在子树里找，起点本身符合时也算', () {
    final list = cssSelect(doc, 'ul.list').single;
    expect(cssSelect(list, 'a').length, 3);
    expect(cssSelect(list, 'ul').single, same(list));
  });

  test('写错的选择器抛 FormatException', () {
    for (final bad in <String>['', 'a[href', 'a:unknown', 'li:eq(x)', 'a,', ':nth-child(foo)', 'a[href~=(]']) {
      expect(() => cssSelect(doc, bad), throwsFormatException, reason: bad);
    }
  });
}
