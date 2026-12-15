package com.miku.hako

import android.content.Context
import org.json.JSONObject

/** 待处理的分集记录独立于视频续播点。写入和取走共用一把锁。 */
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
    fun take(context: Context): List<Map<String, Any>> {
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
        store.edit().clear().apply()
        return events
    }
}
