import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/media/play/rss_source.dart';

const _rss = '''
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0"><channel><title>動漫花園資源網</title>
<item>
  <title><![CDATA[[示例字幕组] 示例动画 第05话 [1080p][简体]]></title>
  <link>http://share.dmhy.org/topics/view/1_demo.html</link>
  <pubDate>Mon, 28 Sep 2026 21:21:55 +0800</pubDate>
  <description><![CDATA[<p>简介</p>]]></description>
  <enclosure url="magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&amp;dn=demo" length="367001600" type="application/x-bittorrent" />
</item>
<item>
  <title>【另一组】示例动画 [01-12][BDRip]</title>
  <link>http://share.dmhy.org/topics/view/2_demo.html</link>
  <description><![CDATA[<a href="magnet:?xt=urn:btih:FEDCBA9876543210FEDCBA9876543210FEDCBA98">磁力</a>]]></description>
</item>
<item>
  <title>重复的条目</title>
  <enclosure url="magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&amp;dn=demo" />
</item>
<item>
  <title>既没有磁力也没有页面</title>
</item>
</channel></rss>
''';

const _atom = '''
<?xml version="1.0" encoding="utf-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <entry>
    <title>示例动画 [03]</title>
    <link href="https://example.org/torrent/3"/>
    <published>2026-11-02T21:30:00Z</published>
    <link rel="enclosure" href="magnet:?xt=urn:btih:ABCDEF0123456789ABCDEF0123456789ABCDEF01"/>
  </entry>
</feed>
''';

void main() {
  group('解析 RSS 资源', () {
    test('enclosure 里的磁力解码实体，读取大小、时间和集数', () {
      final releases = parseRssReleases(_rss);
      expect(releases, hasLength(2));
      final first = releases.first;
      expect(first.title, contains('示例动画'));
      expect(first.magnet, startsWith('magnet:?xt=urn:btih:0123456789'));
      expect(first.magnet, contains('&dn=demo'));
      expect(first.page, 'http://share.dmhy.org/topics/view/1_demo.html');
      expect(first.size, 367001600);
      expect(first.published, DateTime.parse('2026-09-28T21:21:55+08:00'));
      expect(first.episodes?.first, 5);
      expect(first.tags, containsAll(<String>['1080P', '简体']));
    });

    test('描述里的磁力也能认出来，合集的范围照蜜柑的规则算', () {
      final releases = parseRssReleases(_rss);
      // 没写名字的磁力用标题补上 dn。
      expect(releases[1].magnet, startsWith('magnet:?xt=urn:btih:FEDCBA9876543210FEDCBA9876543210FEDCBA98&dn='));
      expect(releases[1].episodes?.first, 1);
      expect(releases[1].episodes?.last, 12);
    });

    test('Atom 的 link/enclosure 也认', () {
      final releases = parseRssReleases(_atom);
      expect(releases, hasLength(1));
      expect(releases.single.magnet, startsWith('magnet:?xt=urn:btih:ABCDEF0123456789'));
      expect(releases.single.page, 'https://example.org/torrent/3');
      expect(releases.single.published, DateTime.parse('2026-11-02T21:30:00Z'));
    });

    test('动漫花园的 length="1" 不当大小；空的 dn 用标题补上', () {
      const body = '<rss><channel><item><title>[组] 示例 第01话</title>'
          '<link>http://share.dmhy.org/topics/view/1.html</link>'
          '<enclosure url="magnet:?xt=urn:btih:J4SCJZ4JNBYTNARI57DDG2DUDTC734NJ&amp;dn=&amp;tr=udp%3A%2F%2Fa" length="1"/>'
          '</item></channel></rss>';
      final release = parseRssReleases(body).single;
      expect(release.size, 0);
      expect(release.magnet, 'magnet:?xt=urn:btih:J4SCJZ4JNBYTNARI57DDG2DUDTC734NJ&dn='
          '${Uri.encodeComponent('[组] 示例 第01话')}&tr=udp%3A%2F%2Fa');
    });

    test('nyaa：用 infoHash 拼磁力，资源页取 guid，大小读 nyaa:size', () {
      const body = '<rss xmlns:nyaa="https://nyaa.si/xmlns/nyaa"><channel><item>'
          '<title>[Group] Show - 05 (1080p)</title>'
          '<link>https://nyaa.si/download/2144666.torrent</link>'
          '<guid isPermaLink="true">https://nyaa.si/view/2144666</guid>'
          '<pubDate>Mon, 10 Aug 2026 21:06:41 -0000</pubDate>'
          '<nyaa:infoHash>551c5aef96741c455ce4019906aec8a491ddf751</nyaa:infoHash>'
          '<nyaa:size>1.5 GiB</nyaa:size>'
          '</item></channel></rss>';
      final release = parseRssReleases(body).single;
      expect(release.magnet, startsWith('magnet:?xt=urn:btih:551c5aef96741c455ce4019906aec8a491ddf751&dn='));
      expect(release.page, 'https://nyaa.si/view/2144666');
      expect(release.size, (1.5 * 1024 * 1024 * 1024).round());
      expect(release.published, DateTime.utc(2026, 8, 10, 21, 6, 41));
    });

    test('不是 RSS/Atom 的正常 XML 返回空列表，坏掉的 XML 抛 FormatException', () {
      expect(parseRssReleases('<html>parked</html>'), isEmpty);
      expect(() => parseRssReleases('<html><body>'), throwsFormatException);
    });
  });
}
