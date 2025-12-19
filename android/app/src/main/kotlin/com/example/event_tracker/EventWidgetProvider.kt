package com.example.event_tracker

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.view.View
import es.antonborri.home_widget.HomeWidgetPlugin
import android.content.SharedPreferences

class EventWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        // Garbage Collection: Clean up stale mappings
        val allWidgetIds = appWidgetManager.getAppWidgetIds(
            android.content.ComponentName(context, EventWidgetProvider::class.java)
        )
        val allWidgetIdsSet = allWidgetIds.toSet()
        val widgetData = HomeWidgetPlugin.getData(context)
        val editor = widgetData.edit()
        var gcPerformed = false

        for ((key, value) in widgetData.all) {
            if (key.startsWith("widget_event_")) {
                val idStr = key.removePrefix("widget_event_")
                val id = idStr.toIntOrNull()
                if (id != null && !allWidgetIdsSet.contains(id)) {
                    editor.remove(key)
                    gcPerformed = true
                }
            }
        }
        if (gcPerformed) {
            editor.apply()
        }

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.event_widget).apply {
                // Open the SharedPreferences used by the home_widget plugin
                val widgetData = HomeWidgetPlugin.getData(context)
                val editor = widgetData.edit()
                var imageLoaded = false
                // Determine event mapping for this widget
                val eventKeyForWidget = "widget_event_$appWidgetId"
                var eventId: String? = widgetData.getString(eventKeyForWidget, null)
                if (eventId == null) {
                    val lastRequested = widgetData.getString("last_requested_event_id", null)
                    if (lastRequested != null) {
                        eventId = lastRequested
                        editor.remove("last_requested_event_id")
                        editor.putString(eventKeyForWidget, eventId)
                        editor.apply()
                    } else {
                        val pinnedCsv = widgetData.getString("pinned_event_ids", "") ?: ""
                        val pinned = pinnedCsv.split(",").filter { it.isNotEmpty() }
                        // Collect already assigned event IDs
                        val assigned = mutableSetOf<String>()
                        for ((k, v) in widgetData.all) {
                            if (k.startsWith("widget_event_")) {
                                val ev = v as? String
                                if (ev != null) assigned.add(ev)
                            }
                        }
                        // Pick first pinned not yet assigned
                        val candidate = pinned.firstOrNull { !assigned.contains(it) }
                        if (candidate != null) {
                            eventId = candidate
                            editor.putString(eventKeyForWidget, eventId)
                            editor.apply()
                        }
                    }
                }
                // Try event-specific image first
                if (eventId != null) {
                    val imagePath = widgetData.getString("widget_image_$eventId", null)
                    if (imagePath != null) {
                        val file = java.io.File(imagePath)
                        if (file.exists()) {
                            val bitmap = android.graphics.BitmapFactory.decodeFile(file.absolutePath)
                            if (bitmap != null) {
                                setImageViewBitmap(R.id.widget_image, bitmap)
                                setViewVisibility(R.id.widget_image, View.VISIBLE)
                                setViewVisibility(R.id.event_title, View.GONE)
                                setViewVisibility(R.id.event_date, View.GONE)
                                setViewVisibility(R.id.event_time, View.GONE)
                                imageLoaded = true
                            }
                        }
                    }
                }
                // Fallback: generic image
                if (!imageLoaded) {
                    val imagePath = widgetData.getString("widget_image", null)
                    if (imagePath != null) {
                        val file = java.io.File(imagePath)
                        if (file.exists()) {
                            val bitmap = android.graphics.BitmapFactory.decodeFile(file.absolutePath)
                            if (bitmap != null) {
                                setImageViewBitmap(R.id.widget_image, bitmap)
                                setViewVisibility(R.id.widget_image, View.VISIBLE)
                                setViewVisibility(R.id.event_title, View.GONE)
                                setViewVisibility(R.id.event_date, View.GONE)
                                setViewVisibility(R.id.event_time, View.GONE)
                                imageLoaded = true
                            }
                        }
                    }
                }

                if (!imageLoaded) {
                    // Fallback to text
                    val title = if (eventId != null) widgetData.getString("event_title_$eventId", null) else null
                    val date = if (eventId != null) widgetData.getString("event_date_$eventId", null) else null
                    val time = if (eventId != null) widgetData.getString("event_time_$eventId", null) else null
                    val finalTitle = title ?: widgetData.getString("event_title", "No Event Selected")
                    val finalDate = date ?: widgetData.getString("event_date", "")
                    val finalTime = time ?: widgetData.getString("event_time", "Tap to select")
                    
                    setTextViewText(R.id.event_title, finalTitle)
                    setTextViewText(R.id.event_date, finalDate)
                    setTextViewText(R.id.event_time, finalTime)
                    
                    setViewVisibility(R.id.widget_image, View.GONE)
                    setViewVisibility(R.id.event_title, View.VISIBLE)
                    setViewVisibility(R.id.event_date, View.VISIBLE)
                    setViewVisibility(R.id.event_time, View.VISIBLE)
                }

                // Create an intent to launch the app when widget is tapped
                val intent = Intent(context, MainActivity::class.java).apply {
                    action = "com.example.event_tracker.OPEN_EVENT"
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }

                val pendingIntent = android.app.PendingIntent.getActivity(
                    context,
                    0,
                    intent,
                    android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
                )

                setOnClickPendingIntent(R.id.widget_container, pendingIntent)
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        val widgetData = HomeWidgetPlugin.getData(context)
        val editor = widgetData.edit()
        
        val pinnedCsv = widgetData.getString("pinned_event_ids", "") ?: ""
        val pinnedList = pinnedCsv.split(",").filter { it.isNotEmpty() }.toMutableList()
        var listChanged = false

        for (appWidgetId in appWidgetIds) {
            val key = "widget_event_$appWidgetId"
            val eventId = widgetData.getString(key, null)
            
            if (eventId != null) {
                if (pinnedList.contains(eventId)) {
                    pinnedList.remove(eventId)
                    listChanged = true
                }
                editor.remove(key)
            }
        }
        
        if (listChanged) {
            editor.putString("pinned_event_ids", pinnedList.joinToString(","))
        }
        editor.apply()
        super.onDeleted(context, appWidgetIds)
    }
}
