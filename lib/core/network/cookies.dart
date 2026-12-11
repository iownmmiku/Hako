import 'package:cookie_jar/cookie_jar.dart';

import '../database/daos/source_kv_dao.dart';

/// 把 cookie_jar 的持久化接到数据库上。
///
/// 每个内容源拿到的实例只读写自己 sourceId 下的 `cookie:` 键，所以不同源的
/// Cookie 互不可见——某个源退出登录不会影响别的源。
class SourceCookieStorage implements Storage {
  SourceCookieStorage(this._dao, this._sourceId);

  static const String keyPrefix = 'cookie:';

  final SourceKvDao _dao;
  final String _sourceId;

  @override
  Future<void> init(bool persistSession, bool ignoreExpires) async {}

  @override
  Future<String?> read(String key) =>
      _dao.read(_sourceId, '$keyPrefix$key');

  @override
  Future<void> write(String key, String value) =>
      _dao.write(_sourceId, '$keyPrefix$key', value);

  @override
  Future<void> delete(String key) =>
      _dao.remove(_sourceId, '$keyPrefix$key');

  /// cookie_jar 会把要删的键都传进来，这里直接按前缀整段清掉更稳妥。
  @override
  Future<void> deleteAll(List<String> keys) =>
      _dao.removeWithPrefix(_sourceId, keyPrefix);
}
