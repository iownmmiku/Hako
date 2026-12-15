import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hako/features/me/about_page.dart';
import 'package:hako/features/media/play/magnet.dart';

void main() {
  const hex = '0123456789abcdef0123456789abcdef01234567';

  test('认得蜜柑、动漫花园给的磁力链接', () {
    expect(isMagnetLink('magnet:?xt=urn:btih:$hex'), isTrue);
    expect(isMagnetLink('magnet:?xt=urn:btih:${hex.toUpperCase()}&dn=%5B%E5%AD%97%E5%B9%95%E7%BB%84%5D'), isTrue);
    expect(isMagnetLink('magnet:?dn=abc&xt=urn:btih:$hex&tr=udp%3A%2F%2Ftracker.example%3A1337'), isTrue);
    // base32 写法的 v1 hash 和 v2 的 btmh。
    expect(isMagnetLink('magnet:?xt=urn:btih:abcdefghijklmnopqrstuvwxyz234567'), isTrue);
    expect(isMagnetLink('magnet:?xt=urn:btmh:1220${'a' * 64}'), isTrue);
    // 前后的空白不算错。
    expect(isMagnetLink('  magnet:?xt=urn:btih:$hex\n'), isTrue);
  });

  test('不是磁力链接的不认', () {
    expect(isMagnetLink(''), isFalse);
    expect(isMagnetLink('https://example.com/a.torrent'), isFalse);
    expect(isMagnetLink('magnet:?dn=only-a-name'), isFalse);
    expect(isMagnetLink('magnet:?xt=urn:btih:1234'), isFalse);
    expect(isMagnetLink('magnet:?xt=urn:btih:${hex}9'), isFalse);
    expect(isMagnetLink('magnet:?xt=urn:btih:$hex\nmagnet:?xt=urn:btih:$hex'), isFalse);
    expect(isMagnetLink('magnet:?xt=urn:sha1:$hex'), isFalse);
  });

  testWidgets('开源许可里列出 BT 播放用的原生库', (tester) async {
    registerNativeLicenses();
    final packages = await tester.runAsync(() async {
      final names = <String>{};
      await for (final entry in LicenseRegistry.licenses) {
        names.addAll(entry.packages);
        if (entry.packages.contains('libtorrent4j')) {
          expect(entry.paragraphs.map((p) => p.text).join('\n'), contains('Alden Torres'));
        }
      }
      return names;
    });
    expect(packages, containsAll(<String>['libtorrent4j', 'libtorrent']));
  });
}
