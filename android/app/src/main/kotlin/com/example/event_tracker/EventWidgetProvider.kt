package com.example.event_tracker

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.view.View
import es.antonborri.home_widget.HomeWidgetPlugin
import android.graphics.Color
import android.app.PendingIntent

class EventWidgetProvider : AppWidgetProvider() {
    
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val widgetData = HomeWidgetPlugin.getData(context)

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.event_widget).apply {
                val eventKeyForWidget = "widget_event_$appWidgetId"
                var eventId = widgetData.getString(eventKeyForWidget, null)
                
                // If this widget doesn't have an event assigned, use last requested or find any event
                if (eventId == null) {
                    // Check for last requested event ID (from Add Widget flow)
                    val lastRequested = widgetData.getString("last_requested_event_id", null)
                    if (lastRequested != null) {
                        eventId = lastRequested
                        widgetData.edit()
                            .putString(eventKeyForWidget, eventId)
                            .remove("last_requested_event_id")
                            .commit()
                    }
                }

                // If still no event ID (Add Widget from launcher), try to use most recent event
                if (eventId == null) {
                    // Find any existing event data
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

                val suffix = if (eventId != null) "_$eventId" else ""

                // FIRST: Try to load full rendered widget image (with Google Fonts and overlay)
                val renderedImagePath = widgetData.getString("widget_image$suffix", null)
                var fullRenderSuccess = false

                // BUG FIX: same staleness check as WidgetConfigActivity.selectEvent —
                // don't trust a cached render older than the event's last update.
                val eventUpdatedAt = widgetData.getString("event_updated_at$suffix", null)?.toLongOrNull() ?: -1L
                val renderedVersion = widgetData.getString("widget_image_version$suffix", null)?.toLongOrNull() ?: -1L
                val isStale = eventUpdatedAt >= 0 && renderedVersion in 0 until eventUpdatedAt

                if (renderedImagePath != null && renderedImagePath.isNotEmpty() && !isStale) {
                    val renderedBitmap = loadImage(renderedImagePath, this)
                    if (renderedBitmap != null) {
                        // Full widget rendered from Flutter successfully
                        setViewVisibility(R.id.event_title, View.GONE)
                        setViewVisibility(R.id.event_time, View.GONE)
                        setInt(R.id.widget_container, "setBackgroundColor", Color.TRANSPARENT)
                        fullRenderSuccess = true
                    }
                }

                if (!fullRenderSuccess) {
                    // FALLBACK: Use native rendering if full Flutter render is missing
                    var loadedBitmap: android.graphics.Bitmap? = null

                    // Try to load background image from cached path
                    val bgImagePath = widgetData.getString("widget_bg_image$suffix", null)
                    
                    if (bgImagePath != null && bgImagePath.isNotEmpty()) {
                        loadedBitmap = loadImage(bgImagePath, this)
                    }
                    
                    // Get text data, font family, and color
                    val title = widgetData.getString("event_title$suffix", if (eventId == null) "Open App to Select Event" else "Loading...")
                    val time = widgetData.getString("event_time$suffix", "") ?: ""
                    val colorStr = widgetData.getString("event_color$suffix", "#2196F3") ?: "#2196F3"
                    val fontColorStr = widgetData.getString("event_font_color$suffix", null)
                    
                    // Calculate text color based on background
                    val hasImage = loadedBitmap != null
                    val bgColor = parseColor(colorStr)
                    val textColor = if (fontColorStr != null) {
                        parseColor(fontColorStr)
                    } else if (hasImage && loadedBitmap != null) {
                        val imageLuminance = calculateBitmapLuminance(loadedBitmap)
                        if (imageLuminance > 0.5) Color.BLACK else Color.WHITE
                    } else {
                        getContrastTextColor(bgColor)
                    }
                    
                    setTextViewText(R.id.event_title, title)
                    setTextViewText(R.id.event_time, time)
                    setTextColor(R.id.event_title, textColor)
                    setTextColor(R.id.event_time, textColor)
                    setViewVisibility(R.id.event_title, View.VISIBLE)
                    setViewVisibility(R.id.event_time, if (time.isNotEmpty()) View.VISIBLE else View.GONE)
                    
                    if (!hasImage) {
                        val bgColor = parseColor(colorStr)
                        setInt(R.id.widget_container, "setBackgroundColor", bgColor)
                        setViewVisibility(R.id.widget_image, View.GONE)
                    } else {
                        setInt(R.id.widget_container, "setBackgroundColor", Color.TRANSPARENT)
                    }
                }

                val intent = Intent(context, MainActivity::class.java).apply {
                    action = "com.example.event_tracker.OPEN_EVENT"
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                }
                val pendingIntent = PendingIntent.getActivity(
                    context, appWidgetId, intent, 
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                setOnClickPendingIntent(R.id.widget_container, pendingIntent)
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private fun loadImage(path: String, views: RemoteViews): android.graphics.Bitmap? {
        return try {
            val file = java.io.File(path)
            if (file.exists()) {
                val bitmap = android.graphics.BitmapFactory.decodeFile(file.absolutePath)
                if (bitmap != null) {
                    views.setImageViewBitmap(R.id.widget_image, bitmap)
                    views.setViewVisibility(R.id.widget_image, View.VISIBLE)
                    bitmap
                } else null
            } else null
        } catch (e: Exception) {
            null
        }
    }
    
    private fun calculateBitmapLuminance(bitmap: android.graphics.Bitmap): Double {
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
        
        android.util.Log.d("EventWidget", "getContrastTextColor: rgb=($r, $g, $b), luminance=$luminance")
        
        // Return white for dark backgrounds, black for light backgrounds
        val result = if (luminance > 0.5) Color.BLACK else Color.WHITE
        android.util.Log.d("EventWidget", "getContrastTextColor: returning ${if (result == Color.BLACK) "BLACK" else "WHITE"}")
        return result
    }
}
