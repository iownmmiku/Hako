import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings.dart';

/// 设置的读写与变更通知。纯逻辑，不依赖 Riverpod，方便单测。
class SettingsStore extends ChangeNotifier {
  SettingsStore(this._prefs, {AppSettings? initial})
    : _value = initial ?? _read(_prefs);

  static const String storageKey = 'app.settings.v1';

  final SharedPreferences _prefs;
  AppSettings _value;

  AppSettings get value => _value;

  static AppSettings _read(SharedPreferences prefs) =>
      AppSettings.decode(prefs.getString(storageKey) ?? '');

  /// 修改设置并落盘。变更会同步通知监听者，磁盘写入在后台完成。
  Future<void> update(AppSettings Function(AppSettings current) mutate) async {
    final next = mutate(_value);
    _value = next;
    notifyListeners();
    await _prefs.setString(storageKey, AppSettings.encode(next));
  }

  /// 把内存里的值写回磁盘，供首次启动写入默认值等情况使用。
  Future<void> persist() =>
      _prefs.setString(storageKey, AppSettings.encode(_value));
}
