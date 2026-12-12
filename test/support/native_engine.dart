import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:path/path.dart' as p;

/// flutter_js 在测试里按名字加载 `quickjs_c_bridge.dll`，而那个 DLL 在它自己的包目录里，
/// 默认的搜索路径找不到。这里先按绝对路径把它加载进进程，之后按名字加载会复用同一个模块。
/// 只对 Windows 上的测试有意义；Android 上它直接从 APK 里加载。
///
/// flutter_tester 里 `Isolate` 的包路径解析接口都不可用，所以直接读工程里的
/// `.dart_tool/package_config.json`（`flutter test` 的工作目录就是工程根）。
void ensureEngineNativeLibrary() {
  if (!Platform.isWindows) return;
  final configFile = File(p.join('.dart_tool', 'package_config.json')).absolute;
  if (!configFile.existsSync()) {
    throw StateError('请在工程根目录运行测试，找不到 ${configFile.path}');
  }
  final config = jsonDecode(configFile.readAsStringSync()) as Map;
  final packages = (config['packages'] as List).cast<Map>();
  final package = packages.firstWhere((it) => it['name'] == 'flutter_js');
  // 新版配置的 rootUri 是包根目录；旧版会一直指到 lib/ 里，所以两种都试。
  final root = p.fromUri(configFile.uri.resolve(package['rootUri'] as String));
  final dll = p.normalize(p.join(root, 'windows', 'shared', 'quickjs_c_bridge.dll'));
  if (!File(dll).existsSync()) {
    throw StateError('找不到 flutter_js 的原生库：$dll');
  }
  DynamicLibrary.open(dll);
}
