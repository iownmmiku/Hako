@file:Suppress("DEPRECATION")

package com.miku.hako

import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.app.PictureInPictureParams
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.icu.text.Collator
import android.icu.text.RuleBasedCollator
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.GestureDetector
import android.view.MotionEvent
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.widget.FrameLayout
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import java.io.File
import java.util.Locale

/** 管理 Media3 播放队列、进度、字幕和手势。 */
@androidx.annotation.OptIn(markerClass = [UnstableApi::class])
internal class VideoPlayerController(
    private val activity: MediaActivity,
    private val body: FrameLayout
) {
    private val prefs get() = activity.prefs
    private val audio by lazy {
        activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    }
    private val history: List<String>
        get() = prefs.getString("history", "").orEmpty().lines().filter { it.isNotEmpty() }

    private var video: ExoPlayer? = null
    private var videoUri: Uri? = null
    private var view: PlayerView? = null
    private var playWhenReady = true
    private var queue = listOf<Uri>()
    // 以下三项和 queue 一一对应，只在 App 传入网络视频时有值；换成本地文件或历史记录时清空。
    private var headers = mapOf<String, String>()
    private var keys = listOf<String>()
    private var numbers = listOf<Int>()
    private var videoKey = ""
    private var index = 0
    private var subjectId: String? = null
    private val firstEpisode by lazy { activity.intent.getIntExtra("firstEpisode", 1).coerceAtLeast(1) }
    private val completed = mutableSetOf<Int>()
    private var retries = 0
    private var introChecked = false
    private var outroSkipped = false
    private val subtitleKey get() = "sub:" + activity.hash(videoKey)
    private var subtitle: Uri? = null
    private var shift = 0L
    private val subFiles = mutableListOf<File>()

    /** 不走网络、自己提供数据的视频（BT 边下边播）用的数据源；为空时按地址走 http、文件等。 */
    var dataSources: DataSource.Factory? = null

    /** 优先恢复队列，否则从历史、系统选择器或网络地址开始播放。 */
    fun open(state: Bundle?, mode: String) {
        if ((mode == "video" || mode == "sniff") && state?.getBoolean("detached") != true) {
            subjectId = activity.intent.getStringExtra("subject")?.takeIf { it.isNotBlank() }
            state?.getIntArray("completedEpisodes")?.let { completed.addAll(it.toList()) }
        }
        val saved = state?.getString("video")
        if (state != null && saved != null) {
            @Suppress("UNCHECKED_CAST")
            headers = (state.getSerializable("headers") as? HashMap<String, String>).orEmpty()
            keys = state.getStringArrayList("keys").orEmpty()
            numbers = state.getIntegerArrayList("episodes").orEmpty()
            queue = state.getStringArrayList("queue")?.map { Uri.parse(it) }
                ?: listOf(Uri.parse(saved))
            play(state.getInt("index"))
            return
        }
        when {
            mode == "history" -> showHistory(fromLaunch = true)
            activity.start.isEmpty() -> {
                if (state == null) pick()
            }
            activity.start.lines().all(activity::validVideo) -> {
                readExtras()
                queue = activity.start.lines().map { Uri.parse(it) }
                play(0)
            }
            else -> activity.finish()
        }
    }

    /** App 随网络视频传来的请求头、续播键和集号。 */
    private fun readExtras() {
        val intent = activity.intent
        @Suppress("UNCHECKED_CAST")
        headers = (intent.getSerializableExtra("headers") as? HashMap<String, String>).orEmpty()
        keys = intent.getStringArrayListExtra("keys").orEmpty()
        numbers = intent.getIntegerArrayListExtra("episodes").orEmpty()
    }

    /** 网页解析出视频地址后开始播放。续播进度记在剧集页地址上，因为解析出的地址每次都不一样。 */
    fun start(url: String, videoHeaders: Map<String, String>, key: String) {
        if (subjectId == null) subjectId = activity.intent.getStringExtra("subject")?.takeIf { it.isNotBlank() }
        readExtras()
        headers = videoHeaders
        keys = listOf(key)
        queue = listOf(Uri.parse(url))
        play(0)
    }

    private fun clearExtras() {
        headers = emptyMap()
        keys = emptyList()
        numbers = emptyList()
    }

    private fun progressKey(i: Int): String = keys.getOrNull(i) ?: queue[i].toString()

    /** 即使尚未选中视频，也保存队列和索引。 */
    fun saveInstanceState(outState: Bundle) {
        outState.putStringArrayList("queue", ArrayList(queue.map { it.toString() }))
        outState.putInt("index", index)
        videoUri?.let { outState.putString("video", it.toString()) }
        outState.putSerializable("headers", HashMap(headers))
        outState.putStringArrayList("keys", ArrayList(keys))
        outState.putIntegerArrayList("episodes", ArrayList(numbers))
        if (activity.intent.hasExtra("subject")) {
            outState.putBoolean("detached", subjectId == null)
            outState.putIntArray("completedEpisodes", completed.toIntArray())
        }
    }

    /** 视频可多选，外挂字幕只选一个文件。 */
    fun pick(sub: Boolean = false) {
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = if (sub) "*/*" else "video/*"
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, !sub)
            }
            activity.startActivityForResult(intent, if (sub) REQUEST_SUBTITLE else REQUEST_VIDEO)
        } catch (e: Exception) {
            activity.hint("没有可用的文件选择器")
        }
    }

    /** 只接受系统选择器返回的 content 地址，并尝试保留视频读取权限。 */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (resultCode != Activity.RESULT_OK || data == null) {
            if (video == null) activity.finish()
            return
        }
        val clip = data.clipData
        val selected = if (clip != null) {
            List(clip.itemCount) { clip.getItemAt(it).uri }
        } else {
            listOfNotNull(data.data)
        }
        val files = selected.filter { it?.scheme == "content" }.filterNotNull()
        if (files.isEmpty()) return

        if (requestCode == REQUEST_SUBTITLE) {
            subtitle = files.first()
            runCatching { activity.contentResolver.takePersistableUriPermission(files.first(), Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            shift = 0
            loadSub()
        } else {
            files.forEach {
                runCatching {
                    activity.contentResolver.takePersistableUriPermission(it, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            }
            if (video != null && subjectId != null) {
                // 播放中改选文件时，无法确定新文件对应第几集。先记下当前这集，再解除绑定。
                recordIfWatched()
                subjectId = null
                activity.hint("新选的视频不再自动记录分集进度")
            }
            if (subjectId != null && files.size > 1) {
                // 文档提供方可能需要联网，避免在主线程逐个查询显示名。
                Thread {
                    val names = files.associateWith { displayName(it) }
                    val collator = Collator.getInstance(Locale.ROOT)
                    (collator as? RuleBasedCollator)?.setNumericCollation(true)
                    val sorted = files.sortedWith { a, b -> collator.compare(names.getValue(a), names.getValue(b)) }
                    activity.runOnUiThread {
                        if (!activity.isFinishing && !activity.isDestroyed) {
                            clearExtras()
                            queue = sorted
                            play(0)
                        }
                    }
                }.start()
            } else {
                clearExtras()
                queue = files
                play(0)
            }
        }
    }

    private fun displayName(uri: Uri): String = runCatching {
        activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(it.getColumnIndexOrThrow(OpenableColumns.DISPLAY_NAME)) else null
        }
    }.getOrNull()?.takeIf { it.isNotBlank() } ?: uri.lastPathSegment.orEmpty()

    /** 两个入口共用历史记录，仅从历史启动时取消或清空会关闭界面。 */
    private fun showHistory(fromLaunch: Boolean) {
        val list = history
        if (fromLaunch && list.isEmpty()) {
            activity.hint("还没有播放记录")
            activity.finish()
            return
        }
        val titles = list.map { Uri.parse(it).lastPathSegment ?: it }.toTypedArray()
        val dialog = AlertDialog.Builder(activity)
            .setTitle(if (fromLaunch) "继续播放" else "最近播放")
            .setItems(titles) { _, i ->
                recordIfWatched()
                subjectId = null
                clearExtras()
                queue = listOf(Uri.parse(list[i]))
                play(0, fromHistory = true)
            }
        if (fromLaunch) {
            dialog.setOnCancelListener { activity.finish() }
        }
        dialog.setNeutralButton("清空记录") { _, _ ->
            val edit = prefs.edit().remove("history")
            list.forEach { edit.remove(activity.hash(it)) }
            edit.apply()
            if (fromLaunch) activity.finish()
        }.show()
    }

    /** 切集前保存原进度，随后按新地址恢复位置和播放器设置。 */
    private fun play(i: Int, fromHistory: Boolean = false) {
        if (i != index || videoUri != queue[i] || fromHistory) recordIfWatched()
        // 播放历史里的视频可能属于其他条目。
        if (fromHistory) subjectId = null
        saveVideo()
        video?.release()
        body.removeAllViews()
        index = i
        val uri = queue[i]
        videoUri = uri
        videoKey = progressKey(i)
        retries = 0
        introChecked = prefs.getInt(activity.hash(videoKey), 0) > 0
        outroSkipped = false
        subtitle = null
        playWhenReady = true
        activity.updateLabel("第 ${episodeNumber(i)} 集")

        val player = ExoPlayer.Builder(activity).setMediaSourceFactory(mediaSources()).build()
        video = player
        val surface = PlayerView(activity)
        view = surface
        surface.player = player
        surface.resizeMode = prefs.getInt("fit", AspectRatioFrameLayout.RESIZE_MODE_FIT)
        surface.subtitleView?.setFractionalTextSize(prefs.getFloat("subSize", DEFAULT_SUBTITLE_SIZE))
        body.addView(surface, MATCH_PARENT, MATCH_PARENT)
        surface.keepScreenOn = false
        // 网络视频和边下边播都可能卡在缓冲上，转圈让人知道还在加载。
        surface.setShowBuffering(PlayerView.SHOW_BUFFERING_WHEN_PLAYING)
        gestures(surface, player)

        player.setAudioAttributes(AudioAttributes.DEFAULT, true)
        player.setHandleAudioBecomingNoisy(true)
        player.setPlaybackSpeed(prefs.getFloat("speed", NORMAL_SPEED))
        player.addListener(playbackListener(player, surface, uri, i))
        player.setMediaItem(MediaItem.fromUri(uri), prefs.getInt(activity.hash(videoKey), 0).toLong())
        player.prepare()
        player.playWhenReady = activity.active
        prefs.getString(subtitleKey, null)?.let {
            subtitle = Uri.parse(it)
            shift = prefs.getLong(subtitleKey + ":shift", 0L)
            loadSub()
        }
    }

    /** 网络请求带上 App 传来的请求头（防盗链的 Referer、服务器令牌等），允许 http 与 https 互相跳转。 */
    private fun mediaSources(): DefaultMediaSourceFactory {
        // 外挂字幕等本地文件仍按地址走文件数据源，只有 torrent:// 交给 [dataSources]。
        dataSources?.let { return DefaultMediaSourceFactory(DefaultDataSource.Factory(activity, it)) }
        val http = DefaultHttpDataSource.Factory().setAllowCrossProtocolRedirects(true)
        headers.entries.firstOrNull { it.key.equals("User-Agent", ignoreCase = true) }?.let { http.setUserAgent(it.value) }
        http.setDefaultRequestProperties(headers.filterKeys { !it.equals("User-Agent", ignoreCase = true) })
        return DefaultMediaSourceFactory(DefaultDataSource.Factory(activity, http))
    }

    /** 切集后忽略旧播放器的进度、错误和自动连播回调。 */
    private fun playbackListener(
        player: ExoPlayer,
        surface: PlayerView,
        uri: Uri,
        i: Int
    ): Player.Listener = object : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            surface.keepScreenOn = isPlaying
            if (!isPlaying && video === player) saveVideo()
        }

        override fun onPositionDiscontinuity(
            oldPosition: Player.PositionInfo,
            newPosition: Player.PositionInfo,
            reason: Int
        ) {
            if (video === player && reason == Player.DISCONTINUITY_REASON_SEEK) {
                saveVideo()
            }
        }

        override fun onPlaybackStateChanged(state: Int) {
            if (video !== player) return
            if (state == Player.STATE_READY && !introChecked && player.duration > 0) {
                introChecked = true
                val intro = prefs.getInt("intro", 0) * 1000L
                if (intro > 0 && player.isCurrentMediaItemSeekable && player.duration > intro * 3 && player.currentPosition < 1000) player.seekTo(intro)
            }
            if (state == Player.STATE_ENDED) {
                recordIfWatched(ended = true)
                prefs.edit().remove(activity.hash(progressKey(i))).apply()
                if (i + 1 < queue.size) {
                    body.post {
                        if (video === player) play(i + 1)
                    }
                } else {
                    activity.immersive(false)
                }
            }
            // 带请求头或续播键的视频离开 App 传来的信息就放不了，不进播放历史。
            if (state == Player.STATE_READY && uri.query == null && uri.fragment == null && headers.isEmpty() && keys.isEmpty()) {
                val entries = (listOf(uri.toString()) + history).distinct().take(HISTORY_LIMIT)
                prefs.edit().putString("history", entries.joinToString("\n")).apply()
            }
        }

        override fun onPlayerError(error: PlaybackException) {
            if (activity.isFinishing || video !== player) return
            if (error.errorCode in listOf(PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED,
                    PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT, PlaybackException.ERROR_CODE_IO_UNSPECIFIED)
                && retries < 2 && uri.scheme in listOf("http","https")) {
                retries++
                activity.hint("网络异常，正在重试 $retries/2")
                body.postDelayed({
                    if (video === player && !activity.isFinishing && !activity.isDestroyed) player.prepare()
                }, retries * 1500L)
                return
            }
            activity.immersive(false)
            AlertDialog.Builder(activity)
                .setMessage("无法播放 · ${error.errorCodeName}")
                .setPositiveButton("重试") { _, _ -> play(i) }
                .setNegativeButton("关闭") { _, _ -> activity.finish() }
                .apply {
                    if (activity.hasFallback()) {
                        setNeutralButton("换同集线路") { _, _ -> activity.switchEpisodeLine() }
                    } else if (i + 1 < queue.size) {
                        setNeutralButton("下一集") { _, _ -> play(i + 1) }
                    } else if (activity.valid(uri.toString())) {
                        setNeutralButton("外部打开") { _, _ -> activity.external(uri.toString()) }
                    }
                }
                .show()
        }
    }

    fun checkpoint() {
        val player = video ?: return
        if (!player.isPlaying) return
        saveVideo()
        val outro = prefs.getInt("outro", 0) * 1000L
        if (!outroSkipped && outro > 0 && player.isCurrentMediaItemSeekable && player.duration > 3 * outro &&
            player.duration - player.currentPosition in 1..outro) {
            outroSkipped = true
            player.seekTo(player.duration)
        }
    }

    private fun episodeNumber(i: Int): Long = when {
        subjectId == null -> i + 1L
        else -> numbers.getOrNull(i)?.toLong() ?: (firstEpisode.toLong() + i)
    }

    /** 只有播完或离开视频时才判断，拖动和定时保存续播点不触发。 */
    private fun recordIfWatched(ended: Boolean = false) {
        val id = subjectId ?: return
        val player = video ?: return
        if (index in completed) return
        if (!ended) {
            val duration = player.duration
            if (duration <= 0 || player.currentPosition < duration - duration / 10) return
        }
        WatchEvents.record(activity, id, activity.intent.getStringExtra("subjectTitle").orEmpty(), episodeNumber(index))
        completed.add(index)
    }

    /** 播放完毕清除续播点，其他情况沿用毫秒整数进度。 */
    private fun saveVideo() {
        val player = video ?: return
        val key = activity.hash(videoKey)
        if (player.playbackState == Player.STATE_ENDED) {
            prefs.edit().remove(key).apply()
        } else if (player.currentPosition > 0 || player.playbackState == Player.STATE_READY) {
            prefs.edit().putInt(key, player.currentPosition.toInt()).apply()
        }
    }

    /** 保持菜单顺序，并按字幕状态和系统能力显示可用项。 */
    fun showMenu() {
        val player = video ?: return
        val actions = linkedMapOf<String, () -> Unit>()
        actions["选集（${index + 1}/${queue.size}）"] = { showEpisodes() }
        actions["播放历史"] = { showHistory(fromLaunch = false) }
        actions["速度 · ${player.playbackParameters.speed}×"] = { showSpeeds(player) }
        actions["画面比例"] = { showResizeModes() }
        actions["外挂字幕 · SRT / VTT"] = { pick(sub = true) }
        for ((key, title) in listOf("intro" to "跳过片头", "outro" to "跳过片尾")) {
            val choices = intArrayOf(0, 15, 30, 45, 60, 75, 90, 120)
            val current = prefs.getInt(key, 0)
            actions["$title · " + if (current == 0) "关闭" else "${current}秒"] = {
                AlertDialog.Builder(activity).setTitle("$title（所有长视频）")
                    .setSingleChoiceItems(choices.map { if (it == 0) "关闭" else "$it 秒" }.toTypedArray(),
                        choices.indexOf(current)) { dialog, position ->
                        prefs.edit().putInt(key, choices[position]).apply()
                        dialog.dismiss()
                    }.show()
            }
        }
        if (subtitle != null) actions["移除外挂字幕"] = {
            prefs.edit().remove(subtitleKey).remove(subtitleKey + ":shift").apply()
            subtitle = null
            player.setMediaItem(MediaItem.fromUri(videoUri!!), player.currentPosition)
            player.prepare()
        }
        actions["字幕大小"] = { showSubtitleSizes() }
        if (subtitle != null) {
            actions["字幕时间 · ${shift}ms"] = { showSubtitleTiming() }
        }
        actions["横屏锁定 / 自动旋转"] = {
            activity.requestedOrientation = if (
                activity.requestedOrientation == ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
            ) {
                ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
            } else {
                ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            activity.packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
        ) {
            actions["画中画"] = {
                runCatching {
                    activity.enterPictureInPictureMode(PictureInPictureParams.Builder().build())
                }.onFailure { activity.hint("画中画不可用") }
            }
        }
        activity.showPopup(actions)
    }

    private fun showEpisodes() {
        val titles = queue.mapIndexed { i, uri ->
            if (subjectId == null) "${i + 1} · ${uri.lastPathSegment}"
            else "第 ${episodeNumber(i)} 集 · ${uri.lastPathSegment}"
        }.toTypedArray()
        AlertDialog.Builder(activity)
            .setTitle("选集 · 播完自动下一集")
            .setItems(titles) { _, i -> play(i) }
            .show()
    }

    private fun showSpeeds(player: ExoPlayer) {
        AlertDialog.Builder(activity)
            .setItems(PLAYBACK_SPEEDS.map { "$it×" }.toTypedArray()) { _, i ->
                player.setPlaybackSpeed(PLAYBACK_SPEEDS[i])
                prefs.edit().putFloat("speed", PLAYBACK_SPEEDS[i]).apply()
            }
            .show()
    }

    private fun showResizeModes() {
        val modes = intArrayOf(
            AspectRatioFrameLayout.RESIZE_MODE_FIT,
            AspectRatioFrameLayout.RESIZE_MODE_ZOOM,
            AspectRatioFrameLayout.RESIZE_MODE_FILL,
            AspectRatioFrameLayout.RESIZE_MODE_FIXED_WIDTH,
            AspectRatioFrameLayout.RESIZE_MODE_FIXED_HEIGHT
        )
        AlertDialog.Builder(activity)
            .setItems(arrayOf("适应", "裁切", "拉伸", "固定宽度", "固定高度")) { _, i ->
                val fit = modes[i]
                view?.resizeMode = fit
                prefs.edit().putInt("fit", fit).apply()
            }
            .show()
    }

    private fun showSubtitleSizes() {
        AlertDialog.Builder(activity)
            .setItems(arrayOf("小", "中", "大", "特大")) { _, i ->
                val size = MIN_SUBTITLE_SIZE + i * SUBTITLE_SIZE_STEP
                view?.subtitleView?.setFractionalTextSize(size)
                prefs.edit().putFloat("subSize", size).apply()
            }
            .show()
    }

    private fun showSubtitleTiming() {
        AlertDialog.Builder(activity)
            .setItems(arrayOf("提前 0.5 秒", "重置", "延后 0.5 秒")) { _, i ->
                shift = if (i == SUBTITLE_RESET_INDEX) {
                    0L
                } else {
                    shift + (i - SUBTITLE_RESET_INDEX) * SUBTITLE_SHIFT_STEP_MS
                }
                loadSub()
            }
            .show()
    }

    /** 后台读取并调整时间轴，回到主线程时再次核对播放器、字幕和偏移。 */
    private fun loadSub() {
        val uri = subtitle ?: return
        val player = video ?: return
        val delay = shift
        Thread {
            try {
                val raw = readSubtitle(uri)
                require(raw.contains("-->"))
                val vtt = raw.startsWith("WEBVTT")
                val text = shiftTimestamps(raw, delay)
                val file = File.createTempFile("subtitle-", if (vtt) ".vtt" else ".srt", activity.cacheDir)
                file.writeText(text)
                activity.runOnUiThread {
                    if (video !== player || subtitle != uri || shift != delay) {
                        file.delete()
                        return@runOnUiThread
                    }
                    val sub = MediaItem.SubtitleConfiguration.Builder(Uri.fromFile(file))
                        .setMimeType(if (vtt) "text/vtt" else "application/x-subrip")
                        .setSelectionFlags(C.SELECTION_FLAG_DEFAULT)
                        .build()
                    val item = MediaItem.Builder()
                        .setUri(videoUri!!)
                        .setSubtitleConfigurations(listOf(sub))
                        .build()
                    player.setMediaItem(item, player.currentPosition)
                    player.prepare()
                    prefs.edit().putString(subtitleKey, uri.toString()).putLong(subtitleKey + ":shift", delay).apply()
                    subFiles.add(file)
                }
            } catch (e: Exception) {
                activity.runOnUiThread {
                    if (video === player && subtitle == uri && delay == shift) {
                        prefs.edit().remove(subtitleKey).remove(subtitleKey + ":shift").apply()
                        subtitle = null
                        activity.hint("无法读取字幕，请重新选择 UTF-8 SRT 或 VTT")
                    }
                }
            }
        }.start()
    }

    private fun readSubtitle(uri: Uri): String {
        return activity.contentResolver.openInputStream(uri)!!.bufferedReader().use { reader ->
            val buffer = CharArray(SUBTITLE_BUFFER_CHARS)
            val out = StringBuilder()
            while (true) {
                val n = reader.read(buffer)
                if (n < 0) break
                require(out.length + n <= MAX_SUBTITLE_CHARS)
                out.append(buffer, 0, n)
            }
            out.toString().removePrefix("\uFEFF")
        }
    }

    /** 保留 SRT 或 VTT 的时间分隔符，调整后不早于零点。 */
    private fun shiftTimestamps(raw: String, delay: Long): String {
        val timestamp = Regex("""(?:(\d+):)?(\d\d):(\d\d)([.,])(\d{3})""")
        return timestamp.replace(raw) { match ->
            val (hours, minutes, seconds, separator, millis) = match.destructured
            val shifted = (hours.toLongOrNull() ?: 0L) * MS_PER_HOUR +
                minutes.toLong() * MS_PER_MINUTE +
                seconds.toLong() * MS_PER_SECOND +
                millis.toLong() + delay
            val ms = shifted.coerceAtLeast(0)
            String.format(
                Locale.ROOT,
                "%02d:%02d:%02d%s%03d",
                ms / MS_PER_HOUR,
                ms / MS_PER_MINUTE % MINUTES_PER_HOUR,
                ms / MS_PER_SECOND % SECONDS_PER_MINUTE,
                separator,
                ms % MS_PER_SECOND
            )
        }
    }

    /** 左半屏调亮度，右半屏调媒体音量，长按临时快进。 */
    @SuppressLint("ClickableViewAccessibility")
    private fun gestures(surface: PlayerView, player: ExoPlayer) {
        var oldSpeed = NORMAL_SPEED
        var fast = false
        var startVolume = 0
        var light = DEFAULT_BRIGHTNESS
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        val listener = object : GestureDetector.SimpleOnGestureListener() {
            override fun onDown(e: MotionEvent): Boolean {
                startVolume = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
                light = activity.window.attributes.screenBrightness.takeIf { it >= 0 } ?: DEFAULT_BRIGHTNESS
                return true
            }

            override fun onSingleTapConfirmed(e: MotionEvent): Boolean {
                if (surface.isControllerFullyVisible) {
                    surface.hideController()
                } else {
                    surface.showController()
                }
                return true
            }

            override fun onLongPress(e: MotionEvent) {
                oldSpeed = player.playbackParameters.speed
                fast = true
                player.setPlaybackSpeed(LONG_PRESS_SPEED)
                activity.hint("3× 快进")
            }

            override fun onScroll(first: MotionEvent?, e: MotionEvent, dx: Float, dy: Float): Boolean {
                if (first == null) return false
                val delta = (first.y - e.y) / surface.height
                if (first.x < surface.width / 2) {
                    activity.window.attributes = activity.window.attributes.apply {
                        screenBrightness = (light + delta).coerceIn(MIN_BRIGHTNESS, MAX_BRIGHTNESS)
                    }
                } else {
                    runCatching {
                        val volume = (startVolume + delta * max).toInt().coerceIn(0, max)
                        audio.setStreamVolume(AudioManager.STREAM_MUSIC, volume, AudioManager.FLAG_SHOW_UI)
                    }
                }
                return true
            }
        }
        val detector = GestureDetector(activity, listener)
        surface.setOnTouchListener { _, e ->
            detector.onTouchEvent(e)
            if (fast && (e.actionMasked == MotionEvent.ACTION_UP || e.actionMasked == MotionEvent.ACTION_CANCEL)) {
                player.setPlaybackSpeed(oldSpeed)
                fast = false
            }
            true
        }
    }

    fun onPictureInPictureModeChanged(pip: Boolean) {
        view?.useController = !pip
        if (pip && playWhenReady) video?.play()
    }

    /** 进入画中画时保持播放，其他情况记住原来的播放意图。 */
    fun onPause() {
        video?.let {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !activity.isInPictureInPictureMode) {
                playWhenReady = it.playWhenReady
                recordIfWatched()
                saveVideo()
                it.pause()
            }
        }
    }

    fun onResume() {
        if (playWhenReady) video?.play()
    }

    fun onStop() {
        recordIfWatched()
        saveVideo()
        video?.pause()
    }

    fun release() {
        video?.release()
        video = null
        subFiles.forEach { it.delete() }
    }

    private companion object {
        const val REQUEST_VIDEO = 1
        const val REQUEST_SUBTITLE = 2
        const val HISTORY_LIMIT = 40
        const val NORMAL_SPEED = 1f
        const val LONG_PRESS_SPEED = 3f
        val PLAYBACK_SPEEDS = floatArrayOf(0.5f, 0.75f, 1f, 1.25f, 1.5f, 2f, 3f)

        const val DEFAULT_BRIGHTNESS = 0.5f
        const val MIN_BRIGHTNESS = 0.02f
        const val MAX_BRIGHTNESS = 1f

        const val DEFAULT_SUBTITLE_SIZE = 0.055f
        const val MIN_SUBTITLE_SIZE = 0.04f
        const val SUBTITLE_SIZE_STEP = 0.015f
        const val SUBTITLE_RESET_INDEX = 1
        const val SUBTITLE_SHIFT_STEP_MS = 500L
        const val SUBTITLE_BUFFER_CHARS = 4_096
        const val MAX_SUBTITLE_CHARS = 2_000_000

        const val MS_PER_HOUR = 3_600_000
        const val MS_PER_MINUTE = 60_000
        const val MS_PER_SECOND = 1_000
        const val MINUTES_PER_HOUR = 60
        const val SECONDS_PER_MINUTE = 60
    }
}
