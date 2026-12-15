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

  /// 上一次写盘的内容，用来判断设置是否真的变了。
  String? _saved;

  /// 修改设置并落盘。变更会同步通知监听者，磁盘写入在后台完成。
  ///
  /// 拖动滑块时会连着收到很多次同样的值。内容没变就既不通知也不写盘，
  /// 免得整个界面（主题也挂在设置上）每一帧都跟着重建。
  Future<void> update(AppSettings Function(AppSettings current) mutate) async {
    final next = mutate(_value);
    final encoded = AppSettings.encode(next);
    if (encoded == (_saved ??= AppSettings.encode(_value))) return;
    _value = next;
    _saved = encoded;
    notifyListeners();
    await _prefs.setString(storageKey, encoded);
  }

  /// 把内存里的值写回磁盘，供首次启动写入默认值等情况使用。
  Future<void> persist() =>
      _prefs.setString(storageKey, AppSettings.encode(_value));
}
