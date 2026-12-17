package com.miku.hako

import android.content.Context
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.MethodChannel

/** 每次仅交给系统引擎一段，退出阅读页后停止继续排队。 */
internal class ReadAloud(private val context: Context) {
    private var engine: TextToSpeech? = null
    private var result: MethodChannel.Result? = null
    private var generation = 0
    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    fun stop() {
        generation++
        result?.success(false)
        result = null
        engine?.stop()
        engine?.shutdown()
        engine = null
    }

    fun start(text: String, reply: MethodChannel.Result) {
        stop()
        val token = generation
        result = reply
        val parts = text.chunked(1500).iterator()
        fun finish(success: Boolean) {
            if (generation != token) return
            result?.success(success)
            result = null
            stop()
        }
        fun next() {
            if (generation != token) return
            if (!parts.hasNext()) return finish(true)
            if (engine?.speak(parts.next(), TextToSpeech.QUEUE_FLUSH, null, "chapter-$token") != TextToSpeech.SUCCESS) finish(false)
        }
        engine = TextToSpeech(context.applicationContext) { status ->
            main.post {
                if (token != generation) return@post
                val tts = engine
                if (status != TextToSpeech.SUCCESS || tts == null) return@post finish(false)
                val locale = if (text.any { it in 'ぁ'..'ヿ' }) java.util.Locale.JAPANESE else java.util.Locale.CHINESE
                if (tts.setLanguage(locale) < 0) return@post finish(false)
                tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(id: String?) = Unit
                    override fun onDone(id: String?) { main.post { next() } }
                    @Deprecated("TTS callback")
                    override fun onError(id: String?) { main.post { finish(false) } }
                })
                next()
            }
        }
    }
}
