package com.example.event_tracker

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.File

/**
 * Shared image helpers for the home-screen widget.
 *
 * Widgets are updated through [android.widget.RemoteViews], and Android caps
 * the total bitmap memory a RemoteViews update may use (it is roughly tied to
 * the screen size). Loading a full-resolution phone photo directly into a
 * RemoteViews ImageView can exceed that cap, and then the *entire update is
 * rejected* - which looks exactly like "the image disappeared".
 *
 * Always decode a downscaled bitmap instead.
 */
object WidgetImageUtils {
    private const val DEFAULT_MAX_WIDTH = 1200
    private const val DEFAULT_MAX_HEIGHT = 800

    fun decodeScaledBitmap(
        path: String,
        maxWidth: Int = DEFAULT_MAX_WIDTH,
        maxHeight: Int = DEFAULT_MAX_HEIGHT,
    ): Bitmap? {
        return try {
            val file = File(path)
            // A zero-length file is a half-written / interrupted download.
            if (!file.exists() || file.length() <= 0L) return null

            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

            var sampleSize = 1
            while (bounds.outWidth / (sampleSize * 2) >= maxWidth ||
                bounds.outHeight / (sampleSize * 2) >= maxHeight
            ) {
                sampleSize *= 2
            }

            val options = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            BitmapFactory.decodeFile(path, options)
        } catch (t: Throwable) {
            // Includes OutOfMemoryError - never take the widget host down.
            null
        }
    }

    /**
     * Rebuild the list of event ids that background refreshes should render,
     * based on the events currently assigned to widget instances.
     */
    fun rebuildPinnedEventIds(
        data: android.content.SharedPreferences,
    ) {
        val ids = linkedSetOf<String>()
        for ((key, value) in data.all) {
            if (key.startsWith("widget_event_") && value is String && value.isNotEmpty()) {
                ids.add(value)
            }
        }
        // Keep ids that were pinned by older app versions but no longer map to
        // a widget instance? No - those are exactly the ones that leaked.
        data.edit().putString("pinned_event_ids", ids.joinToString(",")).apply()
    }
}
