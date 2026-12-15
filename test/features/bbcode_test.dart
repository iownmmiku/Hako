import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/media/bbcode.dart';

void main() {
  test('粗体、斜体、删除线、下划线可以嵌套，退出标签时恢复外层样式', () {
    final spans = parseBBCode('[b]甲[i]乙[/i][/b][s][u]丙[/u][/s]丁').single.spans;
    expect(spans.map((part) => part.text), <String>['甲', '乙', '丙', '丁']);
    expect(spans.first.bold, isTrue);
    expect(spans.first.italic, isFalse);
    expect(spans[1].bold && spans[1].italic, isTrue);
    expect(spans[2].strike && spans[2].underline, isTrue);
    expect(spans[2].bold, isFalse);
    expect(spans.last.strike || spans.last.underline, isFalse);
  });

  test('引用独立成块，换行、表情、未知标签和字面 HTML 正确保留', () {
    final blocks = parseBBCode('前[quote][i]甲\r\n乙(bgm38)[/i][/quote][color=red]<b>后</b>(bgm7)[/color]');
    expect(blocks.map((block) => block.quoted), <bool>[false, true, false]);
    expect(blocks[1].spans.single.text, '甲\n乙[表情]');
    expect(blocks[1].spans.single.italic, isTrue);
    expect(blocks.last.spans.single.text, '<b>后</b>[表情]');
    expect(parseBBCode(''), isEmpty);
  });

  test('链接区分文字和地址，无协议时补 HTTPS，图片仅生成占位链接', () {
    final spans = parseBBCode(
      '[url=www.example.com/a?x=1][b]阅读[/b][/url]'
      '[url]https://example.com/b[/url]'
      '[img]cdn.example.com/c.png[/img]',
    ).single.spans;
    expect(spans.first.text, '阅读');
    expect(spans.first.bold, isTrue);
    expect(spans.first.url, 'https://www.example.com/a?x=1');
    expect(spans[1].text, 'https://example.com/b');
    expect(spans[1].url, spans[1].text);
    expect(spans.last.text, '[图片]');
    expect(spans.last.url, 'https://cdn.example.com/c.png');
    final port = parseBBCode('[url]example.com:8443/info[/url]').single.spans.single;
    expect(port.url, 'https://example.com:8443/info');
  });

  test('非 HTTPS、无主机、带用户信息或空白的地址均不可点击', () {
    for (final address in <String>[
      'http://example.com',
      'javascript:alert(1)',
      'data:text/plain,hello',
      'file:///tmp/example',
      'https:///path',
      'https://user:pass@example.com',
      'https://@example.com',
      'name@example.com',
      'https://bad host.test',
      'https://example.com/\nsecond',
      '/relative',
    ]) {
      final image = parseBBCode('[img]$address[/img]').single.spans.single;
      expect(image.text, '[图片]');
      expect(image.url, isNull, reason: address);
      final link = parseBBCode('[url]$address[/url]').single.spans.single;
      expect(link.text, address);
      expect(link.url, isNull, reason: address);
    }
    final invalid = parseBBCode('[url=http://example.com]普通文字[/url]').single.spans.single;
    expect(invalid.text, '普通文字');
    expect(invalid.url, isNull);
  });

  test('未闭合、错位、多余闭合和过深嵌套均退化为纯文本', () {
    for (final sample in <String>[
      '[b]正文',
      '[quote][b]正文[/quote][/b]',
      '[url=example.com]正文[/url][/i]',
      '[img]正文',
      '${"[b]" * 1000}正文${"[/b]" * 1000}',
    ]) {
      final block = parseBBCode(sample).single;
      expect(block.quoted, isFalse);
      final part = block.spans.single;
      expect(part.text, '正文');
      expect(part.bold, isFalse);
      expect(part.url, isNull);
    }
  });
}
