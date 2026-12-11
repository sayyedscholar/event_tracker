package com.example.event_tracker

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.widget.RemoteViews
import android.view.View
import es.antonborri.home_widget.HomeWidgetPlugin
import android.graphics.Color
import android.app.PendingIntent
import android.util.Log

class EventWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val widgetData = HomeWidgetPlugin.getData(context)

        for (appWidgetId in appWidgetIds) {
            try {
                val views = buildViews(context, widgetData, appWidgetId)
                appWidgetManager.updateAppWidget(appWidgetId, views)
            } catch (t: Throwable) {
                // A failed update must never crash the provider / launcher -
                // it would leave the widget stuck without any image.
                Log.e("EventWidget", "Failed to update widget $appWidgetId", t)
            }
        }

        // Keep the background-refresh list in sync with the widgets that
        // actually exist (deleted widgets used to keep getting re-rendered).
        WidgetImageUtils.rebuildPinnedEventIds(widgetData)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        val widgetData = HomeWidgetPlugin.getData(context)
        val editor = widgetData.edit()
        for (appWidgetId in appWidgetIds) {
            editor.remove("widget_event_$appWidgetId")
        }
        editor.commit()
        WidgetImageUtils.rebuildPinnedEventIds(widgetData)
    }

    private fun buildViews(
        context: Context,
        widgetData: android.content.SharedPreferences,
        appWidgetId: Int
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.event_widget)

        val eventKeyForWidget = "widget_event_$appWidgetId"
        var eventId = widgetData.getString(eventKeyForWidget, null)

        // If this widget doesn't have an event assigned, use last requested or find any event
        if (eventId == null) {
            val lastRequested = widgetData.getString("last_requested_event_id", null)
            if (lastRequested != null) {
                eventId = lastRequested
                widgetData.edit()
                    .putString(eventKeyForWidget, eventId)
                    .remove("last_requested_event_id")
                    .commit()
            }
        }

        // If still no event ID (Add Widget from launcher), use the latest event
        // if known, otherwise any event that already has saved data.
        if (eventId == null) {
            val latestId = widgetData.getString("latest_event_id", null)
            if (!latestId.isNullOrEmpty()) {
                eventId = latestId
                widgetData.edit().putString(eventKeyForWidget, latestId).commit()
            }
        }
        if (eventId == null) {
            val allPrefs = widgetData.all
            for ((key, _) in allPrefs) {
                if (key.startsWith("event_title_")) {
                    val potentialEventId = key.removePrefix("event_title_")
                    if (potentialEventId.isNotEmpty()) {
                        eventId = potentialEventId
                        widgetData.edit().putString(eventKeyForWidget, eventId).commit()
                        break
                    }
                }
            }
        }

        // If the assigned event no longer exists (deleted in the app), the
        // widget used to keep showing its last rendered text/photo forever.
        // Detect that and fall back to another existing event.
        val knownEventIds = widgetData.getString("all_event_ids", "")
            ?.split(",")
            ?.filter { it.isNotEmpty() }
            ?: emptyList()
        if (knownEventIds.isNotEmpty() && (eventId == null || !knownEventIds.contains(eventId))) {
            val latestId = widgetData.getString("latest_event_id", null)
            val replacement = when {
                latestId != null && knownEventIds.contains(latestId) -> latestId
                else -> knownEventIds.firstOrNull { widgetData.contains("event_title_$it") }
                    ?: knownEventIds.first()
            }
            eventId = replacement
            widgetData.edit().putString(eventKeyForWidget, replacement).commit()
        }

        val finalSuffix = if (eventId != null) "_$eventId" else ""

        // FIRST: Try to load full rendered widget image (with Google Fonts and overlay)
        val renderedImagePath = widgetData.getString("widget_image$finalSuffix", null)
        var fullRenderSuccess = false

        // Don't trust a cached render older than the event's last update.
        val eventUpdatedAt =
            widgetData.getString("event_updated_at$finalSuffix", null)?.toLongOrNull() ?: -1L
        val renderedVersion =
            widgetData.getString("widget_image_version$finalSuffix", null)?.toLongOrNull() ?: -1L
        val isStale = eventUpdatedAt >= 0 && renderedVersion in 0 until eventUpdatedAt

        if (renderedImagePath != null && renderedImagePath.isNotEmpty() && !isStale) {
            val renderedBitmap = loadImage(renderedImagePath, views, maxWidth = 1200, maxHeight = 600)
            if (renderedBitmap != null) {
                // Full widget rendered from Flutter successfully
                views.setViewVisibility(R.id.event_title, View.GONE)
                views.setViewVisibility(R.id.event_time, View.GONE)
                views.setInt(R.id.widget_container, "setBackgroundColor", Color.TRANSPARENT)
                fullRenderSuccess = true
            }
        }

        if (!fullRenderSuccess) {
            // FALLBACK: Use native rendering if full Flutter render is missing
            var loadedBitmap: Bitmap? = null

            // Try to load background image from cached path
            val bgImagePath = widgetData.getString("widget_bg_image$finalSuffix", null)
            if (!bgImagePath.isNullOrEmpty()) {
                loadedBitmap = loadImage(bgImagePath, views)
            }

            // Get text data, font family, and color
            val title = widgetData.getString(
                "event_title$finalSuffix",
                if (eventId == null) "Open App to Select Event" else "Loading..."
            )
            val time = widgetData.getString("event_time$finalSuffix", "") ?: ""
            val colorStr = widgetData.getString("event_color$finalSuffix", "#2196F3") ?: "#2196F3"
            val fontColorStr = widgetData.getString("event_font_color$finalSuffix", null)

            // Calculate text color based on background
            val hasImage = loadedBitmap != null
            val bgColor = parseColor(colorStr)
            val textColor = when {
                fontColorStr != null -> parseColor(fontColorStr)
                hasImage && loadedBitmap != null -> {
                    val imageLuminance = calculateBitmapLuminance(loadedBitmap)
                    if (imageLuminance > 0.5) Color.BLACK else Color.WHITE
                }
                else -> getContrastTextColor(bgColor)
            }

            views.setTextViewText(R.id.event_title, title)
            views.setTextViewText(R.id.event_time, time)
            views.setTextColor(R.id.event_title, textColor)
            views.setTextColor(R.id.event_time, textColor)
            views.setViewVisibility(R.id.event_title, View.VISIBLE)
            views.setViewVisibility(
                R.id.event_time,
                if (time.isNotEmpty()) View.VISIBLE else View.GONE
            )

            if (!hasImage) {
                views.setInt(R.id.widget_container, "setBackgroundColor", bgColor)
                views.setViewVisibility(R.id.widget_image, View.GONE)
            } else {
                views.setInt(R.id.widget_container, "setBackgroundColor", Color.TRANSPARENT)
            }
        }

        val intent = Intent(context, MainActivity::class.java).apply {
            action = "com.example.event_tracker.OPEN_EVENT"
            flags = Intent.FLAG_ACTIVITY_NEW_TASK
            eventId?.let { putExtra("event_id", it) }
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            appWidgetId,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        views.setOnClickPendingIntent(R.id.widget_container, pendingIntent)

        return views
    }

    private fun loadImage(
        path: String,
        views: RemoteViews,
        maxWidth: Int = 1200,
        maxHeight: Int = 800
    ): Bitmap? {
        val bitmap = WidgetImageUtils.decodeScaledBitmap(path, maxWidth, maxHeight) ?: return null
        return try {
            views.setImageViewBitmap(R.id.widget_image, bitmap)
            views.setViewVisibility(R.id.widget_image, View.VISIBLE)
            bitmap
        } catch (t: Throwable) {
            Log.e("EventWidget", "Could not attach bitmap from $path", t)
            null
        }
    }

    private fun calculateBitmapLuminance(bitmap: Bitmap): Double {
        val width = bitmap.width
        val height = bitmap.height
        val sampleSize = 10 // Sample every 10th pixel for performance
        var totalLuminance = 0.0
        var sampleCount = 0

        for (x in 0 until width step sampleSize) {
            for (y in 0 until height step sampleSize) {
                val pixel = bitmap.getPixel(x, y)
                val r = Color.red(pixel) / 255.0
                val g = Color.green(pixel) / 255.0
                val b = Color.blue(pixel) / 255.0
                val lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
                totalLuminance += lum
                sampleCount++
            }
        }

        return if (sampleCount > 0) totalLuminance / sampleCount else 0.5
    }

    private fun parseColor(colorStr: String?): Int {
        return try {
            Color.parseColor(colorStr ?: "#2196F3")
        } catch (e: Exception) {
            Color.parseColor("#2196F3")
        }
    }

    private fun getContrastTextColor(backgroundColor: Int): Int {
        // Calculate luminance using WCAG formula
        val r = Color.red(backgroundColor) / 255.0
        val g = Color.green(backgroundColor) / 255.0
        val b = Color.blue(backgroundColor) / 255.0

        val luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b

        Log.d("EventWidget", "getContrastTextColor: rgb=($r, $g, $b), luminance=$luminance")

        // Return white for dark backgrounds, black for light backgrounds
        val result = if (luminance > 0.5) Color.BLACK else Color.WHITE
        Log.d(
            "EventWidget",
            "getContrastTextColor: returning ${if (result == Color.BLACK) "BLACK" else "WHITE"}"
        )
        return result
    }
}
