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
        val editor = widgetData.edit()

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.event_widget).apply {
                val eventKeyForWidget = "widget_event_$appWidgetId"
                var eventId = widgetData.getString(eventKeyForWidget, null)
                
                if (eventId == null) {
                    val lastRequested = widgetData.getString("last_requested_event_id", null)
                    if (lastRequested != null) {
                        eventId = lastRequested
                        editor.putString(eventKeyForWidget, eventId)
                        editor.remove("last_requested_event_id")
                        editor.commit()
                    }
                }

                var imageLoaded = false
                val suffix = if (eventId != null) "_$eventId" else ""

                val imagePath = widgetData.getString("widget_image$suffix", null)
                if (imagePath != null && loadImage(imagePath, this)) {
                    imageLoaded = true
                }

                if (!imageLoaded) {
                    val title = widgetData.getString("event_title$suffix", if (eventId == null) "Select Event" else "Loading...")
                    val time = widgetData.getString("event_time$suffix", "") ?: ""
                    
                    // FIXED: Read color as String and parse it robustly
                    val colorStr = widgetData.getString("event_color$suffix", "#2196F3") ?: "#2196F3"
                    val bgColor = try {
                        Color.parseColor(colorStr)
                    } catch (e: Exception) {
                        Color.parseColor("#2196F3")
                    }

                    setInt(R.id.widget_container, "setBackgroundColor", bgColor)
                    setTextViewText(R.id.event_title, title)
                    setTextViewText(R.id.event_time, time)
                    
                    setViewVisibility(R.id.event_title, View.VISIBLE)
                    setViewVisibility(R.id.event_time, if (time.isNotEmpty()) View.VISIBLE else View.GONE)
                    setViewVisibility(R.id.widget_image, View.GONE)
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

    private fun loadImage(path: String, views: RemoteViews): Boolean {
        return try {
            val file = java.io.File(path)
            if (file.exists()) {
                val bitmap = android.graphics.BitmapFactory.decodeFile(file.absolutePath)
                if (bitmap != null) {
                    views.setImageViewBitmap(R.id.widget_image, bitmap)
                    views.setViewVisibility(R.id.widget_image, View.VISIBLE)
                    views.setViewVisibility(R.id.event_title, View.GONE)
                    views.setViewVisibility(R.id.event_time, View.GONE)
                    true
                } else false
            } else false
        } catch (e: Exception) {
            false
        }
    }
}
