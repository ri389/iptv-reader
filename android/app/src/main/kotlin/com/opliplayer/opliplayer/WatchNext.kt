package com.opliplayer.opliplayer

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.Log
import androidx.tvprovider.media.tv.TvContractCompat
import androidx.tvprovider.media.tv.WatchNextProgram

/** The "Continue watching" row of the TV's home screen (PLT-03). */
object WatchNext {
    /** Makes the row show [items], most recent first, and nothing else of this app. */
    fun publish(context: Context, items: List<Map<String, Any?>>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            sync(context, items)
        } catch (e: RuntimeException) {
            // A TV without this row, or whose maker restricts it.
            Log.w("WatchNext", "Row unavailable: ${e.javaClass.simpleName}")
        }
    }

    private fun sync(context: Context, items: List<Map<String, Any?>>) {
        val resolver = context.contentResolver
        val uri = TvContractCompat.WatchNextPrograms.CONTENT_URI
        val existing = HashMap<String, WatchNextProgram>()
        resolver.query(uri, null, null, null, null)?.use { cursor ->
            while (cursor.moveToNext()) {
                val program = WatchNextProgram.fromCursor(cursor)
                existing[program.internalProviderId ?: "?${program.id}"] = program
            }
        }
        for (item in items) {
            val link = item["link"] as String
            val time = (item["time"] as Number).toLong()
            val old = existing.remove(link)
            // Removed by hand from the home screen: back only once watched again.
            if (old != null && !old.isBrowsable && old.lastEngagementTimeUtcMillis >= time) continue
            val episode = item["episode"] as Number?
            val program = WatchNextProgram.Builder()
                .setType(
                    if (episode == null) {
                        TvContractCompat.WatchNextPrograms.TYPE_MOVIE
                    } else {
                        TvContractCompat.WatchNextPrograms.TYPE_TV_EPISODE
                    },
                )
                .setWatchNextType(TvContractCompat.WatchNextPrograms.WATCH_NEXT_TYPE_CONTINUE)
                .setLastEngagementTimeUtcMillis(time)
                .setInternalProviderId(link)
                .setTitle(item["title"] as String)
                .setLastPlaybackPositionMillis((item["position"] as Number).toInt())
                .setDurationMillis((item["duration"] as Number).toInt())
                .setPosterArtAspectRatio(
                    if (episode == null) {
                        TvContractCompat.PreviewPrograms.ASPECT_RATIO_2_3
                    } else {
                        TvContractCompat.PreviewPrograms.ASPECT_RATIO_16_9
                    },
                )
                .setIntent(
                    Intent(context, MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(Uri.parse(link)),
                )
                .apply {
                    (item["image"] as String?)?.let { setPosterArtUri(Uri.parse(it)) }
                    if (episode != null) {
                        setSeasonNumber((item["season"] as Number).toInt())
                        setEpisodeNumber(episode.toInt())
                    }
                }
                .build()
            if (old != null && old.isBrowsable) {
                resolver.update(
                    TvContractCompat.buildWatchNextProgramUri(old.id), program.toContentValues(), null, null,
                )
            } else {
                if (old != null) resolver.delete(TvContractCompat.buildWatchNextProgramUri(old.id), null, null)
                resolver.insert(uri, program.toContentValues())
            }
        }
        for (old in existing.values) {
            resolver.delete(TvContractCompat.buildWatchNextProgramUri(old.id), null, null)
        }
    }
}
