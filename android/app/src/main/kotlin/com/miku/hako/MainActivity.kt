package com.miku.hako

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Rect
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors

/**
 * 应用自己的原生通道 `hako/system`：读系统代理、选文件、存文件、打开网页、屏幕常亮、
 * 判断是否计流量网络。对应 Dart 侧的 SystemBridge 和 MethodChannelSystemProxyReader。
 */
class MainActivity : FlutterActivity() {
    private val reader = ReadAloud(this)
    private val io = Executors.newSingleThreadExecutor()
    private var pendingPick: MethodChannel.Result? = null
    private var pendingSave: MethodChannel.Result? = null
    private var pendingSavePath: String? = null
    private var pendingNotify: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hako/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "readAloud" -> reader.start(call.argument<String>("text").orEmpty(), result)
                    "stopReading" -> { reader.stop(); result.success(null) }
                    "freeSpace" -> result.success(filesDir.usableSpace)
                    "getProxy" -> result.success(readSystemProxy())
                    "isUnmetered" -> result.success(isUnmetered())
                    "setKeepScreenOn" -> {
                        setKeepScreenOn(call.argument<Boolean>("on") == true)
                        result.success(null)
                    }
                    "openMedia" -> {
                        val media = Intent(this, MediaActivity::class.java)
                            .putExtra("url", call.argument<String>("url"))
                            .putExtra("mode", call.argument<String>("mode"))
                        val alternatives=call.argument<Map<String,String>>("alternatives").orEmpty()
                        media.putStringArrayListExtra("platforms",ArrayList(alternatives.keys))
                        media.putStringArrayListExtra("links",ArrayList(alternatives.values))
                        call.argument<String>("subjectId")?.let { media.putExtra("subject", it) }
                        call.argument<String>("subjectTitle")?.let { media.putExtra("subjectTitle", it) }
                        call.argument<Int>("firstEpisode")?.let { media.putExtra("firstEpisode", it) }
                        call.argument<Map<String, String>>("headers")?.let { media.putExtra("headers", HashMap(it)) }
                        call.argument<List<String>>("keys")?.let { media.putStringArrayListExtra("keys", ArrayList(it)) }
                        call.argument<List<Int>>("episodes")?.let { media.putIntegerArrayListExtra("episodes", ArrayList(it)) }
                        // 网页源的视频匹配规则：matchVideo、matchNested、userAgent、cookies。
                        call.argument<Map<String, String>>("sniff")?.filterKeys { it in SNIFF_KEYS }?.forEach { (key, value) -> media.putExtra(key, value) }
                        result.success(runCatching { startActivity(media); true }.getOrDefault(false))
                    }
                    "pendingWatchEvents" -> result.success(WatchEvents.pending(this))
                    "ackWatchEvent" -> {
                        WatchEvents.acknowledge(this,
                            requireNotNull(call.argument<String>("subjectId")),
                            requireNotNull(call.argument<Number>("episode")).toLong(),
                            requireNotNull(call.argument<Number>("time")).toLong())
                        result.success(null)
                    }
                    "setReminders" -> {
                        AnimeReminders.replace(applicationContext, call.argument<List<Map<String, Any>>>("items").orEmpty())
                        result.success(null)
                    }
                    "notificationsAllowed" -> result.success(AnimeReminders.allowed(this))
                    "requestNotifications" -> requestNotifications(result)
                    "openNotificationSettings" -> result.success(openNotificationSettings())
                    "takeOpenSubject" -> result.success(takeOpenSubject())
                    "openUrl" -> result.success(openUrl(call.argument<String>("url")))
                    "pickFile" -> pickFile(call, result)
                    "readImageRegion" -> io.execute {
                        try {
                            result.success(readImageRegion(call))
                        } catch (error: Exception) {
                            result.error("image_region", error.message, null)
                        }
                    }
                    "saveFile" -> saveFile(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    /// Android 13 起要向用户申请；更早的版本默认允许，用户可以在系统设置里关掉。
    private fun requestNotifications(result: MethodChannel.Result) {
        if (AnimeReminders.allowed(this) || Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(AnimeReminders.allowed(this))
            return
        }
        pendingNotify?.success(false)
        pendingNotify = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFY)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_NOTIFY) return
        pendingNotify?.success(AnimeReminders.allowed(this))
        pendingNotify = null
    }

    private fun openNotificationSettings(): Boolean {
        val intent = if (Build.VERSION.SDK_INT >= 26) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
        }
        return runCatching { startActivity(intent); true }.getOrDefault(false)
    }

    /// 从追番提醒点进来时带的条目，取走就清掉，从最近任务回来也不再重复打开。
    private fun takeOpenSubject(): Map<String, String>? {
        val subject = intent?.getStringExtra(AnimeReminders.EXTRA_SUBJECT) ?: return null
        val title = intent.getStringExtra(AnimeReminders.EXTRA_TITLE).orEmpty()
        intent.removeExtra(AnimeReminders.EXTRA_SUBJECT)
        val replayed = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        return if (replayed) null else mapOf("id" to subject, "title" to title)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    /// 只解码所需的行。解码、缩放和大块数据回传都在后台串行执行。
    @Suppress("DEPRECATION")
    private fun readImageRegion(call: MethodCall): ByteArray {
        val path = requireNotNull(call.argument<String>("path"))
        val top = requireNotNull(call.argument<Int>("top"))
        val bottom = requireNotNull(call.argument<Int>("bottom"))
        val width = requireNotNull(call.argument<Int>("width"))
        val height = requireNotNull(call.argument<Int>("height"))
        val decoder = requireNotNull(BitmapRegionDecoder.newInstance(path, false))
        try {
            val options = BitmapFactory.Options().apply {
                inPreferredConfig = Bitmap.Config.ARGB_8888
                inSampleSize = Integer.highestOneBit((decoder.width / width).coerceAtLeast(1))
            }
            val area = Rect(0, top, decoder.width, bottom)
            val region = requireNotNull(decoder.decodeRegion(area, options))
            try {
                val scaled = Bitmap.createScaledBitmap(region, width, height, true)
                try {
                    val pixels = ByteArray(width * height * 4)
                    scaled.copyPixelsToBuffer(ByteBuffer.wrap(pixels))
                    return pixels
                } finally {
                    if (scaled !== region) scaled.recycle()
                }
            } finally {
                region.recycle()
            }
        } finally {
            decoder.recycle()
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

    private fun isUnmetered(): Boolean? {
        val manager = getSystemService(CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return null
        if (manager.activeNetwork == null) return false
        return !manager.isActiveNetworkMetered
    }

    private fun setKeepScreenOn(on: Boolean) {
        runOnUiThread {
            if (on) {
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
        }
    }

    private fun openUrl(url: String?): Boolean {
        if (url.isNullOrBlank()) return false
        return try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (error: ActivityNotFoundException) {
            false
        }
    }

    // ─────────────── 选文件 / 存文件（系统文件选择器，不需要存储权限） ───────────────

    private fun pickFile(call: MethodCall, result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("busy", "已经有一个文件选择器打开着", null)
            return
        }
        val types = call.argument<List<String>>("mimeTypes") ?: emptyList()
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = if (types.size == 1) types[0] else "*/*"
            if (types.size > 1) putExtra(Intent.EXTRA_MIME_TYPES, types.toTypedArray())
        }
        pendingPick = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_PICK)
        } catch (error: ActivityNotFoundException) {
            pendingPick = null
            result.error("unavailable", "系统里没有文件选择器", null)
        }
    }

    private fun saveFile(call: MethodCall, result: MethodChannel.Result) {
        if (pendingSave != null) {
            result.error("busy", "已经有一个保存对话框打开着", null)
            return
        }
        val path = call.argument<String>("path")
        if (path == null || !File(path).exists()) {
            result.error("missing", "要保存的文件不存在", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = call.argument<String>("mimeType") ?: "application/octet-stream"
            putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: File(path).name)
        }
        pendingSave = result
        pendingSavePath = path
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_SAVE)
        } catch (error: ActivityNotFoundException) {
            pendingSave = null
            pendingSavePath = null
            result.error("unavailable", "系统里没有文件保存器", null)
        }
    }

    @Deprecated("FlutterActivity 不是 ComponentActivity，只能用这个回调")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        val uri = if (resultCode == RESULT_OK) data?.data else null
        when (requestCode) {
            REQUEST_PICK -> {
                val result = pendingPick ?: return
                pendingPick = null
                if (uri == null) {
                    result.success(null)
                    return
                }
                io.execute {
                    try {
                        val target = File(cacheDir, "picked").apply { mkdirs() }
                        val file = File(target, displayName(uri) ?: "picked.bin")
                        contentResolver.openInputStream(uri)?.use { input ->
                            file.outputStream().use { output -> input.copyTo(output) }
                        } ?: throw IllegalStateException("打不开选中的文件")
                        runOnUiThread { result.success(file.absolutePath) }
                    } catch (error: Exception) {
                        runOnUiThread { result.error("io", error.message, null) }
                    }
                }
            }
            REQUEST_SAVE -> {
                val result = pendingSave ?: return
                val path = pendingSavePath
                pendingSave = null
                pendingSavePath = null
                if (uri == null || path == null) {
                    result.success(false)
                    return
                }
                io.execute {
                    try {
                        contentResolver.openOutputStream(uri)?.use { output ->
                            File(path).inputStream().use { input -> input.copyTo(output) }
                        } ?: throw IllegalStateException("打不开保存位置")
                        runOnUiThread { result.success(true) }
                    } catch (error: Exception) {
                        runOnUiThread { result.error("io", error.message, null) }
                    }
                }
            }
        }
    }

    /// 选中文件的显示名，只保留安全的字符。
    private fun displayName(uri: Uri): String? {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val name = cursor.getString(0) ?: return null
                return name.replace(Regex("[^A-Za-z0-9._\\-\\u4e00-\\u9fa5]"), "_")
            }
        }
        return null
    }

    override fun onDestroy() {
        reader.stop()
        io.shutdown()
        super.onDestroy()
    }

    companion object {
        private const val REQUEST_PICK = 4101
        private const val REQUEST_SAVE = 4102
        private const val REQUEST_NOTIFY = 4103
        private val SNIFF_KEYS = setOf("matchVideo", "matchNested", "userAgent", "cookies")
    }
}
