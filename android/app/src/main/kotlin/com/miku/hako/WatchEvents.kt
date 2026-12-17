package com.miku.hako

import android.content.Context
import org.json.JSONObject

/** 待处理的分集记录独立于视频续播点。读取和确认分开，只有已落库的事件才移除。 */
internal object WatchEvents {
    private fun prefs(context: Context) = context.getSharedPreferences("watch_events", Context.MODE_PRIVATE)

    @Synchronized
    fun record(context: Context, subjectId: String, title: String, episode: Long) {
        val event = JSONObject()
            .put("subjectId", subjectId)
            .put("title", title)
            .put("episode", episode)
            .put("time", System.currentTimeMillis())
        prefs(context).edit().putString("$subjectId:$episode", event.toString()).apply()
    }

    @Synchronized
    fun pending(context: Context): List<Map<String, Any>> {
        val store = prefs(context)
        val events = store.all.values.mapNotNull { value ->
            runCatching {
                val event = JSONObject(value as String)
                mapOf<String, Any>(
                    "subjectId" to event.getString("subjectId"),
                    "title" to event.getString("title"),
                    "episode" to event.getLong("episode"),
                    "time" to event.getLong("time")
                )
            }.getOrNull()
        }.sortedBy { it.getValue("time") as Long }
        return events
    }

    @Synchronized
    fun acknowledge(context: Context, subject: String, episode: Long, time: Long) {
        val key = "$subject:$episode"
        val store = prefs(context)
        val event = store.getString(key, null) ?: return
        // 播放器可能在这批记录写库期间再次播放同一集。
        if (JSONObject(event).getLong("time") == time) {
            store.edit().remove(key).apply()
        }
    }
}
