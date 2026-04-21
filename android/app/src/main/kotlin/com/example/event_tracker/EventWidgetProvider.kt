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

                var loadedBitmap: android.graphics.Bitmap? = null
                val suffix = if (eventId != null) "_$eventId" else ""

                // Try to load background image from cached path
                val bgImagePath = widgetData.getString("widget_bg_image$suffix", null)
                
                if (bgImagePath != null && bgImagePath.isNotEmpty()) {
                    loadedBitmap = loadImage(bgImagePath, this)
                }
                
                // DO NOT fallback to old rendered images - they contain baked-in text
                // which causes double text rendering. Only use background images.

                // Get text data, font family, and color
                val title = widgetData.getString("event_title$suffix", if (eventId == null) "Open App to Select Event" else "Loading...")
                val time = widgetData.getString("event_time$suffix", "") ?: ""
                val fontFamily = widgetData.getString("widget_font_family$suffix", "Default")
                val colorStr = widgetData.getString("event_color$suffix", "#2196F3") ?: "#2196F3"
                
                // Calculate text color based on background
                val hasImage = loadedBitmap != null
                val bgColor = parseColor(colorStr)
                val textColor = if (hasImage && loadedBitmap != null) {
                    // Analyze image brightness to choose text color
                    val imageLuminance = calculateBitmapLuminance(loadedBitmap)
                    val color = if (imageLuminance > 0.5) Color.BLACK else Color.WHITE
                    color
                } else {
                    // On solid color, use adaptive contrast
                    val calculatedColor = getContrastTextColor(bgColor)
                    calculatedColor
                }
                
                // Set text with adaptive color
                setTextViewText(R.id.event_title, title)
                setTextViewText(R.id.event_time, time)
                setTextColor(R.id.event_title, textColor)
                setTextColor(R.id.event_time, textColor)
                setViewVisibility(R.id.event_title, View.VISIBLE)
                setViewVisibility(R.id.event_time, if (time.isNotEmpty()) View.VISIBLE else View.GONE)
                
                // Apply font family if not default
                if (fontFamily != null && fontFamily != "Default") {
                    try {
                        when (fontFamily.lowercase()) {
                            "serif", "times" -> {
                                setInt(R.id.event_title, "setTypeface", android.graphics.Typeface.SERIF.style)
                                setInt(R.id.event_time, "setTypeface", android.graphics.Typeface.SERIF.style)
                            }
                            "monospace", "courier" -> {
                                setInt(R.id.event_title, "setTypeface", android.graphics.Typeface.MONOSPACE.style)
                                setInt(R.id.event_time, "setTypeface", android.graphics.Typeface.MONOSPACE.style)
                            }
                        }
                    } catch (e: Exception) {
                        // Font not supported, use default
                    }
                }

                if (!hasImage) {
                    // No background image - show solid color background
                    val bgColor = parseColor(colorStr)
                    setInt(R.id.widget_container, "setBackgroundColor", bgColor)
                    setViewVisibility(R.id.widget_image, View.GONE)
                } else {
                    // Background image loaded - make container transparent
                    setInt(R.id.widget_container, "setBackgroundColor", Color.TRANSPARENT)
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
