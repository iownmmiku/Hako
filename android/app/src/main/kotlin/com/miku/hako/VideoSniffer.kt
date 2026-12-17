package com.miku.hako

import android.annotation.SuppressLint
import android.net.Uri
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import java.util.Collections

/**
 * 打开剧集页，盯着网页发出的请求，找到第一个像视频的地址就交给播放器。
 *
 * 规则来自网页源配置（App 通过 Intent 传入）：
 * - `matchVideo`：命中的请求就是视频。有名为 `v` 的分组时取分组，否则取整个地址。
 * - `matchNested`：命中的请求是内嵌播放页，把它当作页面打开，继续在里面找。
 *
 * 网页一直显示着：要人机验证的站点由用户自己完成；超时没找到时，用户也可以直接在网页里看。
 */
internal class VideoSniffer(
    private val activity: MediaActivity,
    private val body: FrameLayout,
    private val page: String,
    private val onFound: (String, Map<String, String>) -> Unit,
) {
    private val intent get() = activity.intent
    private val video = pattern(intent.getStringExtra("matchVideo"))
    private val nested = pattern(intent.getStringExtra("matchNested"))
    private val loaded: MutableSet<String> = Collections.synchronizedSet(mutableSetOf(page))
    private var web: WebView? = null

    @Volatile
    private var done = false

    private val timeout = Runnable {
        if (!done && web != null) {
            activity.updateLabel("没找到视频地址")
            if (activity.hasFallback()) activity.switchEpisodeLine() else activity.hint("没找到视频地址，可以直接在网页里播放")
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    fun open() {
        if (video == null) {
            activity.hint("这个源的视频匹配规则无效")
            activity.finish()
            return
        }
        val view = WebView(activity)
        web = view
        body.addView(view, MATCH_PARENT, MATCH_PARENT)
        view.settings.apply {
            allowFileAccess = false
            allowContentAccess = false
            javaScriptEnabled = true
            domStorageEnabled = true
            // 不少站点的播放器要自动开始播放才会去请求视频。
            mediaPlaybackRequiresUserGesture = false
            mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
            setSupportMultipleWindows(false)
            intent.getStringExtra("userAgent")?.takeIf { it.isNotBlank() }?.let { userAgentString = it }
        }
        val cookies = CookieManager.getInstance()
        intent.getStringExtra("cookies").orEmpty()
            .split(';', '\n')
            .map { it.trim() }
            .filter { it.contains('=') }
            .forEach { cookies.setCookie(page, it) }
        view.webViewClient = client()
        view.loadUrl(page)
        body.postDelayed(timeout, TIMEOUT_MS)
    }

    private fun client() = object : WebViewClient() {
        /** 只放行网页地址，拦下跳转到其他 App 的链接。 */
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            val scheme = request.url.scheme
            return scheme != "http" && scheme != "https"
        }

        /** 在后台线程上调用，结果切回主线程处理。 */
        override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
            if (done) return null
            val url = request.url.toString()
            val pattern = nested
            if (!request.isForMainFrame && pattern != null && pattern.containsMatchIn(url) && loaded.add(url)) {
                view.post { if (!done) view.loadUrl(url) }
                return null
            }
            val match = video?.find(url) ?: return null
            val found = runCatching { match.groups["v"]?.value }.getOrNull() ?: url
            if (!found.startsWith("http://") && !found.startsWith("https://")) return null
            done = true
            val referer = request.requestHeaders.entries
                .firstOrNull { it.key.equals("Referer", ignoreCase = true) }?.value
            view.post { finish(found, referer) }
            return null
        }
    }

    private fun finish(url: String, referer: String?) {
        if (web == null) return
        @Suppress("UNCHECKED_CAST", "DEPRECATION")
        val headers = (intent.getSerializableExtra("headers") as? HashMap<String, String>).orEmpty().toMutableMap()
        // 源没指定 Referer 时，沿用网页请求视频时自带的那个，很多站点靠它防盗链。
        if (headers.keys.none { it.equals("Referer", ignoreCase = true) } && !referer.isNullOrBlank()) {
            headers["Referer"] = referer
        }
        CookieManager.getInstance().getCookie(url)?.takeIf { it.isNotBlank() }?.let { headers["Cookie"] = it }
        destroy()
        onFound(url, headers)
    }

    fun canGoBack(): Boolean = web?.canGoBack() == true

    fun goBack() {
        web?.goBack()
    }

    fun destroy() {
        done = true
        body.removeCallbacks(timeout)
        val view = web ?: return
        web = null
        view.stopLoading()
        body.removeView(view)
        view.destroy()
    }

    private companion object {
        const val TIMEOUT_MS = 45_000L

        fun pattern(text: String?): Regex? =
            text?.takeIf { it.isNotBlank() }?.let { runCatching { Regex(it) }.getOrNull() }
    }
}
