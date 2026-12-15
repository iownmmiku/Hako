package com.miku.hako

import android.app.AlertDialog
import android.graphics.Color
import android.net.Uri
import android.os.SystemClock
import android.text.format.Formatter
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.BaseDataSource
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSpec
import org.libtorrent4j.AddTorrentParams
import org.libtorrent4j.Priority
import org.libtorrent4j.SessionHandle
import org.libtorrent4j.SessionManager
import org.libtorrent4j.SessionParams
import org.libtorrent4j.SettingsPack
import org.libtorrent4j.Sha1Hash
import org.libtorrent4j.TorrentFlags
import org.libtorrent4j.TorrentHandle
import org.libtorrent4j.TorrentInfo
import org.libtorrent4j.swig.settings_pack
import java.io.File
import java.io.IOException
import java.io.InterruptedIOException
import java.io.RandomAccessFile
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

/**
 * 磁力链接边下边播。
 *
 * 用 libtorrent 只下载选中的那一个视频文件。播放器通过 [TorrentDataSource] 读文件：读到哪里，
 * 就把那里往后的一段分片设成限时下载，分片下好、校验通过后直接从磁盘读。
 * 下载内容放在缓存目录里，退出播放就连同任务一起删除，不留下做种。
 *
 * 所有 libtorrent 的启动、轮询和清理都在同一个后台线程上按顺序执行，
 * 所以上一次播放的清理一定先于下一次的启动完成。
 */
@androidx.annotation.OptIn(markerClass = [UnstableApi::class])
internal class TorrentStream(
    private val activity: MediaActivity,
    private val body: FrameLayout,
    private val magnet: String,
    private val onReady: (url: String, key: String) -> Unit,
) {
    /** 每次播放一个子目录。缓存根目录只在没有别的任务时整个清掉（清理上次异常退出留下的文件）。 */
    private val root = File(activity.cacheDir, "bt")
    private val dir = File(root, SystemClock.elapsedRealtimeNanos().toString())

    /** 只在后台线程上读写。 */
    private var started = false
    @Volatile private var session: SessionManager? = null
    @Volatile private var hash: Sha1Hash? = null
    @Volatile private var handle: TorrentHandle? = null
    @Volatile private var info: TorrentInfo? = null
    @Volatile private var file = -1
    @Volatile private var closed = false
    private var ticking: ScheduledFuture<*>? = null
    private var overlay: TextView? = null
    private var name = ""
    private val begun = SystemClock.elapsedRealtime()

    /** 上一次设了限时下载的起点分片；播放器跳到窗口以外时清掉旧的限时，重新排。 */
    private var focused = -1
    private var firstPiece = 0
    private var lastPiece = 0

    /** 给播放器用的数据源。 */
    val dataSources = DataSource.Factory { TorrentDataSource(this) }

    /** 选中文件的大小。 */
    val fileSize: Long
        get() = info?.takeIf { file >= 0 }?.files()?.fileSize(file) ?: 0L

    /** 选中文件在磁盘上的位置。 */
    val path: File
        get() = File(dir, requireNotNull(info).files().filePath(file))

    fun open() {
        showOverlay("正在连接 BT 网络…")
        worker.execute(::start)
    }

    private fun start() {
        if (closed) return
        if (live == 0) root.deleteRecursively()
        live++
        started = true
        try {
            dir.mkdirs()
            hash = AddTorrentParams.parseMagnetUri(magnet).infoHashes.best
            val manager = SessionManager(false)
            session = manager
            manager.start(SessionParams(settings()))
            manager.download(withTrackers(magnet), dir, TorrentFlags.SEQUENTIAL_DOWNLOAD.or_(TorrentFlags.DEFAULT_DONT_DOWNLOAD))
        } catch (error: Throwable) {
            // 缺少对应架构的原生库时是 UnsatisfiedLinkError，磁力链接格式不对时是 IllegalArgumentException。
            val reason = if (error is IllegalArgumentException) "磁力链接格式不对" else "这台设备上用不了 BT 播放"
            ui { fail("$reason（${error.message ?: error.javaClass.simpleName}）") }
            return
        }
        ticking = worker.scheduleWithFixedDelay(::tick, 0, 1, TimeUnit.SECONDS)
    }

    private fun settings(): SettingsPack = SettingsPack()
        .uploadRateLimit(UPLOAD_LIMIT)
        .connectionsLimit(CONNECTIONS)
        // 默认在“没有要下的文件”时会断开做种的节点；选文件前正是这种状态，断开后还得重新连。
        .setBoolean(settings_pack.bool_types.close_redundant_connections.swigValue(), false)

    /** 每秒一次：等任务加上、等种子信息、更新下载状态。出错时跳过这一次，免得定时任务就此停掉。 */
    private fun tick() {
        try {
            step()
        } catch (ignored: RuntimeException) {
            // 任务刚被移除等瞬时状态，下一秒再看。
        }
    }

    private fun step() {
        if (closed) return
        val manager = session ?: return
        val current = handle?.takeIf { it.isValid }
            ?: hash?.let { manager.find(it) }?.takeIf { it.isValid }?.also { handle = it }
        if (current == null) {
            ui { setOverlay("正在添加任务…") }
            return
        }
        val status = current.status()
        val seconds = (SystemClock.elapsedRealtime() - begun) / 1000
        if (info == null) {
            if (status.hasMetadata()) {
                val torrent = current.torrentFile() ?: return
                info = torrent
                ui { choose(torrent) }
            } else {
                val text = buildString {
                    append("正在获取种子信息…\n已连上 ${status.numPeers()} 个节点 · DHT ${manager.dhtNodes()} · $seconds 秒")
                    if (seconds >= SLOW_SECONDS && status.numPeers() == 0) {
                        append("\n\n还没找到节点，这个种子可能已经没人做种了")
                    }
                }
                ui { setOverlay(text) }
            }
            return
        }
        if (file < 0) return
        val wanted = status.totalWanted()
        val percent = if (wanted > 0) status.totalWantedDone() * 100 / wanted else 0
        val text = "${speed(status.downloadPayloadRate().toLong())} · ${status.numPeers()} 个节点 · 已下 $percent% · $name"
        ui { activity.updateLabel(text) }
    }

    /** 种子里有多个视频时让用户选一个；只有一个时直接播。 */
    private fun choose(torrent: TorrentInfo) {
        val files = torrent.files()
        val videos = (0 until files.numFiles())
            .filter { !files.padFileAt(it) && files.fileName(it).substringAfterLast('.', "").lowercase(Locale.ROOT) in VIDEO_TYPES }
            .sortedBy { naturalKey(files.filePath(it)) }
        when {
            videos.isEmpty() -> fail("种子里没有能播放的视频文件")
            videos.size == 1 -> select(videos.single())
            else -> {
                setOverlay("种子里有 ${videos.size} 个视频，选一个播放")
                AlertDialog.Builder(activity)
                    .setTitle("选择要播放的文件")
                    .setItems(videos.map { "${files.fileName(it)}  ·  ${size(files.fileSize(it))}" }.toTypedArray()) { _, which ->
                        select(videos[which])
                    }
                    .setOnCancelListener { activity.finish() }
                    .show()
            }
        }
    }

    private fun select(index: Int) {
        val torrent = info ?: return
        val files = torrent.files()
        val total = files.fileSize(index)
        dir.mkdirs()
        val free = dir.usableSpace
        if (free < total + SPARE_BYTES) {
            fail("存储空间不够：这个文件 ${size(total)}，手机只剩 ${size(free)}")
            return
        }
        name = files.fileName(index)
        firstPiece = torrent.mapFile(index, 0, 1).piece()
        lastPiece = torrent.mapFile(index, (total - 1).coerceAtLeast(0), 1).piece()
        file = index
        setOverlay("正在缓冲…")
        val id = requireNotNull(hash).toHex()
        worker.execute {
            if (closed) return@execute
            val current = handle ?: return@execute
            current.prioritizeFiles(Array(files.numFiles()) { if (it == index) Priority.DEFAULT else Priority.IGNORE })
            focus(firstPiece)
            // MP4 的 moov、MKV 的 Cues 常在文件末尾，播放器打开时就会去读，先一起要。
            for (k in 0 until TAIL_PIECES) {
                val piece = lastPiece - k
                if (piece <= firstPiece + k) break
                current.setPieceDeadline(piece, DEADLINE_STEP_MS * (k + 1))
            }
        }
        onReady("torrent://$id/$index", "torrent:$id:$index")
    }

    /** 把 [piece] 往后一段分片设成限时下载，越靠前越急。 */
    @Synchronized
    private fun focus(piece: Int) {
        if (piece == focused) return
        val current = handle ?: return
        val torrent = info ?: return
        val window = (WINDOW_BYTES / torrent.pieceLength()).toInt().coerceIn(MIN_WINDOW, MAX_WINDOW)
        if (focused >= 0 && (piece < focused || piece > focused + window)) current.clearPieceDeadlines()
        for (k in 0 until window) {
            val target = piece + k
            if (target > lastPiece) break
            if (!current.havePiece(target)) current.setPieceDeadline(target, DEADLINE_STEP_MS * k)
        }
        focused = piece
    }

    /** 等文件里 [position] 所在的分片下好，返回从这里开始能连续读的字节数。播放器的读线程调用。 */
    fun await(position: Long): Long {
        val torrent = info ?: throw IOException("种子信息还没准备好")
        val current = handle ?: throw IOException("下载任务已结束")
        val request = torrent.mapFile(file, position, 1)
        val piece = request.piece()
        focus(piece)
        while (!current.havePiece(piece)) {
            if (closed) throw IOException("播放已关闭")
            try {
                Thread.sleep(WAIT_STEP_MS)
            } catch (error: InterruptedException) {
                Thread.currentThread().interrupt()
                throw InterruptedIOException("读取被取消")
            }
        }
        return (torrent.pieceSize(piece) - request.start()).toLong()
    }

    /** 退出播放：停掉任务、删除已下载的内容。播放器要先释放。 */
    fun release() {
        if (closed) return
        closed = true
        worker.execute {
            ticking?.cancel(false)
            // 给还在等分片的读线程一点时间退出，再拆任务。
            SystemClock.sleep(RELEASE_GRACE_MS)
            val manager = session
            session = null
            runCatching { handle?.takeIf { it.isValid }?.let { manager?.remove(it, SessionHandle.DELETE_FILES) } }
            runCatching { manager?.stop() }
            handle = null
            info = null
            dir.deleteRecursively()
            if (started) live--
        }
    }

    private fun showOverlay(text: String) {
        val box = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(48, 48, 48, 48)
        }
        box.addView(ProgressBar(activity))
        val label = TextView(activity).apply {
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, 32, 0, 0)
            this.text = text
        }
        box.addView(label)
        overlay = label
        body.addView(box, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
    }

    private fun setOverlay(text: String) {
        overlay?.text = text
    }

    private fun fail(text: String) {
        if (activity.isFinishing) return
        setOverlay(text)
        AlertDialog.Builder(activity)
            .setMessage(text)
            .setPositiveButton("关闭") { _, _ -> activity.finish() }
            .setOnCancelListener { activity.finish() }
            .show()
    }

    private fun ui(block: () -> Unit) {
        activity.runOnUiThread {
            if (!closed && !activity.isFinishing) block()
        }
    }

    private fun size(bytes: Long): String = Formatter.formatShortFileSize(activity, bytes)

    private fun speed(bytes: Long): String = "${size(bytes)}/s"

    companion object {
        /** 所有 BT 任务共用一个线程，前一次的清理和后一次的启动不会交错。 */
        /** 正在进行的任务数，只在 [worker] 上读写。 */
        private var live = 0

        private val worker: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor { task ->
            Thread(task, "hako-bt").apply { isDaemon = true }
        }

        private val VIDEO_TYPES = setOf("mkv", "mp4", "m4v", "mov", "webm", "avi", "ts", "m2ts", "flv", "3gp", "mpg", "mpeg")

        /** 蜜柑等站给的磁力链接常常不带 tracker，只靠 DHT 找节点很慢；没有时补上几个常用的公共 tracker。 */
        private val TRACKERS = listOf(
            "udp://tracker.opentrackr.org:1337/announce",
            "http://tracker.opentrackr.org:1337/announce",
            "udp://open.stealth.si:80/announce",
            "udp://tracker.torrent.eu.org:451/announce",
            "udp://exodus.desync.com:6969/announce",
            "http://t.nyaatracker.com/announce",
            "https://tr.bangumi.moe:9696/announce",
        )

        private const val UPLOAD_LIMIT = 200 * 1024
        private const val CONNECTIONS = 200
        private const val SLOW_SECONDS = 45
        private const val WINDOW_BYTES = 24L * 1024 * 1024
        private const val MIN_WINDOW = 4
        private const val MAX_WINDOW = 48
        private const val TAIL_PIECES = 2
        private const val DEADLINE_STEP_MS = 250
        private const val WAIT_STEP_MS = 50L
        private const val RELEASE_GRACE_MS = 300L
        private const val SPARE_BYTES = 64L * 1024 * 1024

        /** 磁力链接：magnet:? 开头，带 BitTorrent 的 info hash。 */
        fun valid(url: String): Boolean =
            Regex("^magnet:\\?\\S*\\bxt=urn:bt(ih|mh):[0-9a-z]+", RegexOption.IGNORE_CASE).containsMatchIn(url)

        internal fun withTrackers(uri: String): String =
            if (Regex("[?&]tr=").containsMatchIn(uri)) uri else uri + TRACKERS.joinToString("") { "&tr=" + Uri.encode(it) }

        /** 文件名里的数字补齐位数，按“第 2 集排在第 10 集前面”的顺序排。 */
        private fun naturalKey(path: String): String =
            path.lowercase(Locale.ROOT).replace(Regex("\\d+")) { it.value.trimStart('0').padStart(12, '0') }
    }
}

/** 从边下边播的文件里读数据：要读的分片还没下好时，在这里等。 */
@androidx.annotation.OptIn(markerClass = [UnstableApi::class])
internal class TorrentDataSource(private val stream: TorrentStream) : BaseDataSource(true) {
    private var uri: Uri? = null
    private var reader: RandomAccessFile? = null
    private var position = 0L
    private var remaining = 0L
    private var opened = false

    override fun open(dataSpec: DataSpec): Long {
        uri = dataSpec.uri
        transferInitializing(dataSpec)
        val size = stream.fileSize
        if (dataSpec.position > size) throw DataSourceException(PlaybackException.ERROR_CODE_IO_READ_POSITION_OUT_OF_RANGE)
        position = dataSpec.position
        remaining = if (dataSpec.length == C.LENGTH_UNSET.toLong()) size - position else minOf(dataSpec.length, size - position)
        opened = true
        transferStarted(dataSpec)
        return remaining
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        if (remaining == 0L) return C.RESULT_END_OF_INPUT
        val ready = stream.await(position)
        val want = minOf(length.toLong(), remaining, ready).toInt()
        val file = reader ?: RandomAccessFile(stream.path, "r").also { reader = it }
        file.seek(position)
        val read = file.read(buffer, offset, want)
        if (read <= 0) throw IOException("分片已下载但文件里读不到数据")
        position += read
        remaining -= read
        bytesTransferred(read)
        return read
    }

    override fun getUri(): Uri? = uri

    override fun close() {
        uri = null
        try {
            reader?.close()
        } finally {
            reader = null
            if (opened) {
                opened = false
                transferEnded()
            }
        }
    }
}
