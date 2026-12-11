package com.miku.mangaflow

import android.net.ConnectivityManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mangaflow/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getProxy" -> result.success(readSystemProxy())
                    else -> result.notImplemented()
                }
            }
    }

    /// 读取系统当前的 HTTP 代理（Wi-Fi 或 APN 里配置的那个）；没有则返回 null。
    private fun readSystemProxy(): Map<String, Any?>? {
        val manager = getSystemService(CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return null
        val proxy = manager.defaultProxy ?: return null
        return mapOf(
            "host" to proxy.host,
            "port" to proxy.port,
            "pacUrl" to proxy.pacFileUrl?.toString(),
        )
    }
}
