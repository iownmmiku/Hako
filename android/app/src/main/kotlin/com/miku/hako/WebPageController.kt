package com.miku.hako

import android.app.AlertDialog
import android.graphics.Bitmap
import android.net.Uri
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.ProgressBar
import java.net.HttpURLConnection

/** 管理内置网页、平台切换、网页全屏和在线阅读进度。 */
internal class WebPageController(
    private val activity: MediaActivity,
    private val body: FrameLayout,
    private val mode: String,
    private val start: String
) {
    private val prefs get() = activity.prefs
    private val reading get() = mode == "book"
    private val key by lazy { activity.hash(start) }
    private lateinit var choices: List<Pair<String, String>>
    private var page: WebView? = null
    private var failedPage = false
    private var restoringWeb = false
    private var full: View? = null
    private var callback: WebChromeClient.CustomViewCallback? = null

    val hasCustomView: Boolean get() = full != null

    /** 网页组件初始化完成后，优先加载符合续读条件的地址。 */
    fun open() {
        val web = WebView(activity)
        page = web
        choices = activity.platformLinks().filter { activity.valid(it.second) }
        body.addView(web, MATCH_PARENT, MATCH_PARENT)
        val progress = ProgressBar(activity, null, android.R.attr.progressBarStyleHorizontal)
        body.addView(progress, MATCH_PARENT, WRAP_CONTENT)
        activity.showWebBar(Uri.parse(start).host) { showMenu(web) }
        configure(web)

        val resume = if (reading) prefs.getString(key, null)?.takeIf(::canResume) else null
        web.webChromeClient = chromeClient(web, progress)
        web.webViewClient = pageClient(web, resume)
        web.loadUrl(resume ?: start)
    }

    /** 不向网页暴露原生接口，禁用本地访问、混合内容和多窗口。 */
    private fun configure(web: WebView) {
        web.settings.apply {
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            javaScriptEnabled = true
            domStorageEnabled = true
            mediaPlaybackRequiresUserGesture = true
            setSupportMultipleWindows(false)
            builtInZoomControls = true
            displayZoomControls = false
            if (reading) textZoom = prefs.getInt("zoom", DEFAULT_ZOOM)
        }
    }

    private fun showMenu(web: WebView) {
        val actions = linkedMapOf<String, () -> Unit>(
            "刷新" to { web.reload() },
            "回到作品页" to { web.loadUrl(start) },
            "浏览器打开" to { activity.external(web.url?.takeIf(activity::valid) ?: start) },
            "浏览器打开原始链接" to { activity.external(start) }
        )
        if (reading) {
            actions["放大字号"] = { zoom(web, ZOOM_STEP) }
            actions["缩小字号"] = { zoom(web, -ZOOM_STEP) }
            actions["清除续读位置"] = {
                prefs.edit().remove(key).remove(key + "y").apply()
                web.loadUrl(start)
            }
        }
        if (mode == "anime") {
            if (choices.size > 1) {
                actions["切换播放平台"] = { switchSite(web) }
            }
            actions["播放 / 暂停"] = {
                web.evaluateJavascript(TOGGLE_VIDEO) {
                    if (it != "true") activity.hint("请使用站内播放按钮")
                }
            }
            actions["网页全屏"] = { activity.immersive(true) }
        }
        activity.showPopup(actions)
    }

    private fun zoom(web: WebView, delta: Int) {
        val size = (web.settings.textZoom + delta).coerceIn(MIN_ZOOM, MAX_ZOOM)
        web.settings.textZoom = size
        prefs.edit().putInt("zoom", size).apply()
        activity.hint("字号 $size%")
    }

    private fun switchSite(web: WebView) {
        AlertDialog.Builder(activity)
            .setTitle("切换播放平台")
            .setItems(choices.map { it.first }.toTypedArray()) { _, i ->
                web.loadUrl(choices[i].second)
            }
            .show()
    }

    /** 处理加载进度和站内播放器请求的自定义全屏视图。 */
    private fun chromeClient(web: WebView, progress: ProgressBar): WebChromeClient {
        return object : WebChromeClient() {
            override fun onProgressChanged(view: WebView, value: Int) {
                progress.progress = value
                progress.visibility = if (value == PAGE_COMPLETE) View.GONE else View.VISIBLE
            }

            override fun onShowCustomView(view: View, cb: WebChromeClient.CustomViewCallback) {
                if (full != null) {
                    cb.onCustomViewHidden()
                    return
                }
                full = view
                callback = cb
                web.visibility = View.GONE
                body.addView(view, MATCH_PARENT, MATCH_PARENT)
                activity.immersive(true)
            }

            override fun onHideCustomView() = exitFull()
        }
    }

    /** 先还原网页和系统栏，再通知网页退出全屏。 */
    fun exitFull() {
        full?.let { body.removeView(it) }
        full = null
        page?.visibility = View.VISIBLE
        activity.immersive(false)
        val cb = callback
        callback = null
        cb?.onCustomViewHidden()
    }

    /** 拦截不合规的跳转，仅在主框架发生错误时弹窗。 */
    private fun pageClient(web: WebView, resume: String?): WebViewClient {
        var restore = resume != null
        return object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (activity.valid(request.url.toString())) return false
                if (request.isForMainFrame && request.hasGesture()) {
                    activity.hint("请用菜单在浏览器打开原始链接")
                }
                return true
            }

            override fun onPageStarted(view: WebView, url: String, icon: Bitmap?) {
                restoringWeb = restore && url == resume
                failedPage = false
                activity.updateLabel(Uri.parse(url).host)
            }

            override fun onPageFinished(view: WebView, url: String) {
                if (url != view.url || !activity.valid(url)) return
                activity.updateLabel(Uri.parse(url).host)
                if (restore && url == resume) {
                    restore = false
                    restoreScroll(view, url)
                }
            }

            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (request.isForMainFrame) pageFailure(view)
            }

            override fun onReceivedHttpError(
                view: WebView,
                request: WebResourceRequest,
                response: WebResourceResponse
            ) {
                if (request.isForMainFrame && response.statusCode >= HttpURLConnection.HTTP_BAD_REQUEST) {
                    pageFailure(view)
                }
            }

            private fun pageFailure(view: WebView) {
                if (activity.isFinishing || activity.isDestroyed || failedPage) return
                failedPage = true
                AlertDialog.Builder(activity)
                    .setMessage("页面加载失败，请检查网络或使用浏览器")
                    .setPositiveButton("重试") { _, _ -> view.reload() }
                    .setNegativeButton("浏览器") { _, _ -> activity.external(start) }
                    .setNeutralButton(if (choices.size > 1) "切换平台" else "返回作品页") { _, _ ->
                        if (choices.size > 1) switchSite(web) else view.loadUrl(start)
                    }
                    .show()
            }
        }
    }

    /** 页面高度可能分批变化，只有滚动位置仍未被用户改变时才重试。 */
    private fun restoreScroll(view: WebView, url: String) {
        val y = prefs.getInt(key + "y", 0)
        var last = 0
        view.postDelayed({
            if (view.url == url) restoringWeb = false
        }, RESTORE_TIMEOUT_MS)
        for (wait in RESTORE_DELAYS_MS) {
            view.postDelayed({
                if (page != null && view.url == url && view.scrollY == last && last < y) {
                    view.scrollTo(0, y)
                    last = view.scrollY
                }
            }, wait)
        }
    }

    /** 只续读同一站点、不含查询或片段且路径符合条件的页面。 */
    private fun canResume(url: String): Boolean {
        val uri = Uri.parse(url)
        return activity.valid(url) && uri.authority == Uri.parse(start).authority &&
            uri.query == null && uri.fragment == null &&
            !Regex("login|auth|account|register|payment", RegexOption.IGNORE_CASE).containsMatchIn(uri.path.orEmpty())
    }

    fun checkpoint() {
        if (reading) saveWeb()
    }

    /** 恢复滚动期间不回写，作品页也不能覆盖已有的章节进度。 */
    private fun saveWeb() {
        if (restoringWeb) return
        val web = page ?: return
        val url = web.url ?: return
        if (!failedPage && reading && canResume(url) && web.progress == PAGE_COMPLETE &&
            (url != start || prefs.getString(key, null) == start || !prefs.contains(key))
        ) {
            if (prefs.getString(key, null) != url || prefs.getInt(key + "y", MISSING_SCROLL_Y) != web.scrollY) {
                prefs.edit().putString(key, url).putInt(key + "y", web.scrollY).apply()
            }
        }
    }

    fun canGoBack(): Boolean = page?.canGoBack() == true

    fun goBack() {
        page?.goBack()
    }

    fun onPause() {
        page?.let { web ->
            if (mode == "anime") {
                web.evaluateJavascript(
                    "document.querySelectorAll('video,audio').forEach(function(v){v.pause()})",
                    null
                )
            }
            web.onPause()
            saveWeb()
        }
    }

    fun onResume() {
        page?.onResume()
    }

    fun onStop() {
        page?.onPause()
    }

    fun destroy() {
        page?.destroy()
        page = null
    }

    private companion object {
        const val DEFAULT_ZOOM = 100
        const val MIN_ZOOM = 70
        const val MAX_ZOOM = 220
        const val ZOOM_STEP = 15
        const val PAGE_COMPLETE = 100
        const val MISSING_SCROLL_Y = -1
        const val RESTORE_TIMEOUT_MS = 2_850L
        val RESTORE_DELAYS_MS = listOf(200L, 600L, 1_400L, 2_800L)

        const val TOGGLE_VIDEO = "(function(){" +
            "const v=document.querySelector('video');" +
            "if(!v)return false;" +
            "if(v.paused)v.play();" +
            "else v.pause();" +
            "return true})()"
    }
}
