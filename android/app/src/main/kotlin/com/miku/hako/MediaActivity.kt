@file:Suppress("DEPRECATION")

package com.miku.hako

import android.app.Activity
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.text.TextUtils
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.PopupMenu
import android.widget.TextView
import android.widget.Toast
import java.security.MessageDigest

/** 解析媒体入口，管理顶栏、全屏和两个控制器的生命周期。 */
class MediaActivity : Activity() {
    private val mode by lazy { intent.getStringExtra("mode").orEmpty() }
    internal val start by lazy { intent.getStringExtra("url").orEmpty() }
    internal val prefs by lazy { getSharedPreferences("media_progress", MODE_PRIVATE) }
    internal var active = false
        private set

    private lateinit var body: FrameLayout
    private lateinit var bar: LinearLayout
    private lateinit var label: TextView
    private lateinit var player: VideoPlayerController
    private var web: WebPageController? = null
    private var sniffer: VideoSniffer? = null
    private var torrent: TorrentStream? = null

    private val checkpoint = object : Runnable {
        override fun run() {
            player.checkpoint()
            web?.checkpoint()
            body.postDelayed(this, CHECKPOINT_INTERVAL_MS)
        }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        createLayout()
        player = VideoPlayerController(this, body)
        body.postDelayed(checkpoint, CHECKPOINT_INTERVAL_MS)
        createBar()

        if (mode == "sniff") {
            button("全屏") { immersive(true) }
            button("菜单") { player.showMenu() }
            if (state?.getString("video") != null) {
                player.open(state, mode)
            } else if (validVideo(start)) {
                sniff()
            } else {
                finish()
            }
        } else if (mode == "torrent") {
            // 磁力链接边下边播。重建界面时不恢复旧队列（下载任务已随旧界面删除），从磁力链接重新开始，续播点照旧。
            label.text = "BT 边下边播"
            button("全屏") { immersive(true) }
            button("菜单") { player.showMenu() }
            if (TorrentStream.valid(start)) torrent() else finish()
        } else if (mode == "video" || mode == "history") {
            label.text = "播放器"
            button("全屏") { immersive(true) }
            button("文件") { player.pick() }
            button("菜单") { player.showMenu() }
            player.open(state, mode)
        } else if (valid(start)) {
            try {
                val controller = WebPageController(this, body, mode, start)
                web = controller
                controller.open()
            } catch (e: Exception) {
                hint("系统网页组件不可用，请使用浏览器")
                external(start)
                finish()
            }
        } else {
            finish()
        }
    }

    /** 在网页里等视频请求出现，找到后交给播放器；找不到时网页留着，用户可以直接在网页里看。 */
    internal fun hasFallback() = mode == "sniff" && platformLinks().any { it.second != start && valid(it.second) }

    internal fun switchEpisodeLine() {
        val choices = platformLinks().filter { it.second != start && valid(it.second) }
        if (choices.isEmpty() || isFinishing || isDestroyed) return
        android.app.AlertDialog.Builder(this).setTitle("同一集的其他线路")
            .setItems(choices.map { it.first }.toTypedArray()) { _, i ->
                startActivity(android.content.Intent(intent).putExtra("url", choices[i].second))
                finish()
            }.setNegativeButton("取消", null).show()
    }

    private fun sniff() {
        updateLabel("正在查找视频地址…")
        sniffer = VideoSniffer(this, body, start) { url, headers ->
            sniffer = null
            player.start(url, headers, start)
        }.also { it.open() }
    }

    private fun torrent() {
        val stream = TorrentStream(this, body, start) { url, key ->
            player.dataSources = torrent?.dataSources
            player.start(url, emptyMap(), key)
        }
        torrent = stream
        stream.open()
    }

    private fun createLayout() {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.BLACK)
            fitsSystemWindows = true
        }
        bar = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
        root.addView(bar, MATCH_PARENT, WRAP_CONTENT)
        body = FrameLayout(this)
        root.addView(body, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        setContentView(root)
    }

    private fun createBar() {
        button("关闭") { finish() }
        label = TextView(this).apply {
            setTextColor(Color.WHITE)
            setSingleLine()
            ellipsize = TextUtils.TruncateAt.END
        }
        bar.addView(label, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
    }

    /** 按传入次序配对平台和链接，忽略没有配对的项。 */
    internal fun platformLinks(): List<Pair<String, String>> {
        val platforms = intent.getStringArrayListExtra("platforms").orEmpty()
        val links = intent.getStringArrayListExtra("links").orEmpty()
        return platforms.zip(links)
    }

    internal fun showWebBar(host: String?, onMenu: () -> Unit) {
        updateLabel(host)
        button("返回") { onBackPressed() }
        button("菜单", onMenu)
    }

    internal fun updateLabel(text: String?) {
        label.text = text
    }

    private fun button(text: String, action: () -> Unit) {
        val button = Button(this, null, android.R.attr.borderlessButtonStyle).apply {
            this.text = text
            minWidth = 0
            minimumWidth = 0
            setPadding(BUTTON_PADDING_PX, 0, BUTTON_PADDING_PX, 0)
            setTextColor(Color.WHITE)
            setOnClickListener { action() }
        }
        bar.addView(button)
    }

    /** 菜单按控制器传入的顺序排列，锚定到同一顶栏。 */
    internal fun showPopup(actions: Map<String, () -> Unit>) {
        PopupMenu(this, bar).apply {
            actions.keys.forEach { menu.add(it) }
            setOnMenuItemClickListener {
                actions[it.title.toString()]?.invoke()
                true
            }
            show()
        }
    }

    internal fun hint(text: String) {
        Toast.makeText(this, text, Toast.LENGTH_SHORT).show()
    }

    /** 播放和阅读进度沿用原始地址的 SHA-256 小写十六进制键。 */
    internal fun hash(url: String): String = MessageDigest.getInstance("SHA-256")
        .digest(url.toByteArray())
        .joinToString("") { "%02x".format(it) }

    /** 网络地址只接受有主机名且不含用户信息的 HTTPS 链接。 */
    internal fun valid(url: String): Boolean {
        val uri = Uri.parse(url)
        return uri.scheme == "https" && !uri.host.isNullOrEmpty() && uri.userInfo == null
    }

    /** 视频地址还允许 http：自建媒体服务器多在局域网里，没有证书。 */
    internal fun validVideo(url: String): Boolean {
        val uri = Uri.parse(url)
        return (uri.scheme == "https" || uri.scheme == "http") && !uri.host.isNullOrEmpty() && uri.userInfo == null
    }

    internal fun external(url: String) {
        if (!valid(url)) return
        try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
        } catch (e: Exception) {
            hint("没有可用的浏览器")
        }
    }

    /** 同步切换顶栏和系统栏，网页自定义视图由网页控制器管理。 */
    internal fun immersive(enabled: Boolean) {
        bar.visibility = if (enabled) View.GONE else View.VISIBLE
        window.decorView.systemUiVisibility = if (enabled) {
            View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
        } else {
            View.SYSTEM_UI_FLAG_VISIBLE
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        player.onActivityResult(requestCode, resultCode, data)
    }

    override fun onPictureInPictureModeChanged(pip: Boolean, config: Configuration) {
        super.onPictureInPictureModeChanged(pip, config)
        immersive(pip)
        player.onPictureInPictureModeChanged(pip)
    }

    /** 先退出全屏，再回退网页历史，最后关闭界面。 */
    override fun onBackPressed() {
        when {
            web?.hasCustomView == true || bar.visibility == View.GONE -> web?.exitFull() ?: immersive(false)
            web?.canGoBack() == true -> web?.goBack()
            sniffer?.canGoBack() == true -> sniffer?.goBack()
            else -> finish()
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        player.saveInstanceState(outState)
        super.onSaveInstanceState(outState)
    }

    override fun onPause() {
        active = false
        web?.onPause()
        player.onPause()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        active = true
        web?.onResume()
        player.onResume()
    }

    override fun onStop() {
        player.onStop()
        web?.onStop()
        super.onStop()
    }

    override fun onDestroy() {
        if (web?.hasCustomView == true) {
            web?.exitFull()
        }
        body.removeCallbacks(checkpoint)
        player.release()
        // 播放器先释放，再停 BT 任务、删缓存。
        torrent?.release()
        body.removeAllViews()
        web?.destroy()
        sniffer?.destroy()
        super.onDestroy()
    }

    private companion object {
        const val CHECKPOINT_INTERVAL_MS = 1_000L
        const val BUTTON_PADDING_PX = 20
    }
}
