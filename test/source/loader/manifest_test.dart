import 'package:flutter_test/flutter_test.dart';
import 'package:mangaflow/source/loader/manifest.dart';

void main() {
  group('SourceManifest', () {
    const valid = '''
{"id":"mangadex","name":"MangaDex","version":"1.2.0","minAppVersion":"0.1.0",
 "lang":"multi","nsfw":false,"capabilities":["explore","search","read"],"rateLimit":4,
 "userAgent":"MangaFlow/0.1.0"}
''';

    test('解析合法的清单', () {
      final manifest = SourceManifest.parse(valid);
      expect(manifest.id, 'mangadex');
      expect(manifest.name, 'MangaDex');
      expect(manifest.version, '1.2.0');
      expect(manifest.rateLimit, 4.0);
      expect(manifest.userAgent, 'MangaFlow/0.1.0');
      expect(manifest.canRead, true);
      expect(manifest.canTrack, false);
      expect(manifest.nsfw, false);
    });

    test('缺字段、id 不合法、版本号不合法都报 ManifestException', () {
      expect(() => SourceManifest.parse('不是 JSON'), throwsA(isA<ManifestException>()));
      expect(() => SourceManifest.parse('[]'), throwsA(isA<ManifestException>()));
      expect(
        () => SourceManifest.parse('{"id":"a","version":"1.0.0"}'),
        throwsA(isA<ManifestException>().having((e) => e.message, 'message', contains('name'))),
      );
      expect(
        () => SourceManifest.parse('{"id":"Bad Id","name":"x","version":"1.0.0"}'),
        throwsA(isA<ManifestException>().having((e) => e.message, 'message', contains('只能由'))),
      );
      expect(
        () => SourceManifest.parse('{"id":"../evil","name":"x","version":"1.0.0"}'),
        throwsA(isA<ManifestException>()),
      );
      expect(
        () => SourceManifest.parse('{"id":"a","name":"x","version":"one"}'),
        throwsA(isA<ManifestException>().having((e) => e.message, 'message', contains('版本号'))),
      );
    });

    test('minAppVersion 门控', () {
      final manifest = SourceManifest.parse('{"id":"a","name":"x","version":"1.0.0","minAppVersion":"0.2.0"}');
      expect(manifest.supportsApp('0.1.0'), false);
      expect(manifest.supportsApp('0.2.0'), true);
      expect(manifest.supportsApp('1.0.0'), true);
      expect(SourceManifest.parse('{"id":"a","name":"x","version":"1.0.0"}').supportsApp('0.0.1'), true);
    });

    test('奇怪的字段类型被宽容地忽略', () {
      final manifest = SourceManifest.parse(
        '{"id":"a","name":"x","version":"1.0.0","capabilities":["read",3,null],"rateLimit":-1,"nsfw":"yes"}',
      );
      expect(manifest.capabilities, <String>['read']);
      expect(manifest.rateLimit, isNull);
      expect(manifest.nsfw, false);
    });
  });

  group('Version', () {
    test('按数字比较，缺的段当 0', () {
      expect(Version.parse('1.2.10') > Version.parse('1.2.9'), true);
      expect(Version.parse('1.2') == Version.parse('1.2.0'), true);
      expect(Version.parse('1.2').hashCode, Version.parse('1.2.0').hashCode);
      expect(Version.parse('v2.0.0') > Version.parse('1.99.99'), true);
    });

    test('预发布版本排在同号正式版之前，构建号被忽略', () {
      expect(Version.parse('1.0.0-beta.1') < Version.parse('1.0.0'), true);
      expect(Version.parse('1.0.0-alpha') < Version.parse('1.0.0-beta'), true);
      expect(Version.parse('1.0.0+5') == Version.parse('1.0.0'), true);
    });

    test('不合法的版本号', () {
      expect(Version.tryParse(''), isNull);
      expect(Version.tryParse('1.x'), isNull);
      expect(() => Version.parse('abc'), throwsFormatException);
    });
  });
}
