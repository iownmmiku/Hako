import 'package:flutter_test/flutter_test.dart';
import 'package:hako/core/storage/settings.dart';
import 'package:hako/core/storage/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppSettings', () {
    test('默认值', () {
      expect(AppSettings.defaults.themeMode, AppThemeMode.system);
      expect(AppSettings.defaults.useDynamicColor, isFalse);
      expect(AppSettings.defaults.seedColorValue, isNull);
      expect(AppSettings.defaults.showNsfw, isFalse);
      expect(AppSettings.defaults.readingMode, ReadingMode.webtoon);
      expect(AppSettings.defaults.proxyMode, ProxyModeSetting.system);
    });

    test('JSON 往返不丢字段', () {
      final original = AppSettings.defaults.copyWith(
        themeMode: AppThemeMode.dark,
        seedColorValue: 0xFF123456,
        showNsfw: true,
        libraryDisplayMode: LibraryDisplayMode.list,
        portraitColumns: 5,
        readingMode: ReadingMode.rightToLeft,
        readerBrightness: 0.5,
        preloadPages: 9,
        webtoonMaxWidth: 0,
        proxyMode: ProxyModeSetting.manual,
        proxyHost: '127.0.0.1',
        proxyPort: 7890,
        requestTimeoutSeconds: 12,
        imageCacheLimitMB: 512,
      );
      final restored = AppSettings.decode(AppSettings.encode(original));
      expect(restored.toJson(), original.toJson());
    });

    test('损坏或格式不对的数据回退到默认值', () {
      expect(AppSettings.decode('not json').toJson(), AppSettings.defaults.toJson());
      expect(AppSettings.decode('[1,2]').toJson(), AppSettings.defaults.toJson());
      expect(AppSettings.decode('').toJson(), AppSettings.defaults.toJson());
    });

    test('旧版本或未知字段被安全忽略', () {
      final settings = AppSettings.fromJson(<String, Object?>{
        'readingMode': 'somethingRemovedLater',
        'themeMode': 'dark',
        'someFutureField': 42,
        'preloadPages': 'not an int',
      });
      expect(settings.readingMode, AppSettings.defaults.readingMode);
      expect(settings.themeMode, AppThemeMode.dark);
      expect(settings.preloadPages, AppSettings.defaults.preloadPages);
    });

    test('copyWith 可以设置也可以清空种子色', () {
      const base = AppSettings.defaults;
      expect(base.copyWith(seedColorValue: 0xFFABCDEF).seedColorValue, 0xFFABCDEF);
      expect(
        base.copyWith(seedColorValue: 0xFFABCDEF).copyWith(seedColorValue: null).seedColorValue,
        isNull,
      );
      // 不传种子色参数时保持原值。
      expect(
        const AppSettings(seedColorValue: 7).copyWith(themeMode: AppThemeMode.dark).seedColorValue,
        7,
      );
    });
  });

  group('SettingsStore', () {
    test('update 通知监听者并落盘，重启后能读回', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = SettingsStore(prefs);
      addTearDown(store.dispose);

      var notifications = 0;
      store.addListener(() => notifications++);

      await store.update(
        (current) => current.copyWith(
          themeMode: AppThemeMode.dark,
          proxyMode: ProxyModeSetting.manual,
        ),
      );

      expect(notifications, 1);
      expect(store.value.themeMode, AppThemeMode.dark);
      expect(prefs.getString(SettingsStore.storageKey), contains('"themeMode":"dark"'));

      final reopened = SettingsStore(prefs);
      addTearDown(reopened.dispose);
      expect(reopened.value.themeMode, AppThemeMode.dark);
      expect(reopened.value.proxyMode, ProxyModeSetting.manual);
    });

    test('值没变时不通知也不写盘', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final store = SettingsStore(prefs);
      addTearDown(store.dispose);

      var notifications = 0;
      store.addListener(() => notifications++);

      // 和默认值一样：什么都不该发生。
      await store.update((current) => current.copyWith(readerBrightness: 1));
      expect(notifications, 0);
      expect(prefs.getString(SettingsStore.storageKey), isNull);

      await store.update((current) => current.copyWith(readerBrightness: 0.8));
      await store.update((current) => current.copyWith(readerBrightness: 0.8));
      expect(notifications, 1);

      await store.update((current) => current.copyWith(readerBrightness: 1));
      expect(notifications, 2);
      expect(store.value.readerBrightness, 1);
    });
  });
}
