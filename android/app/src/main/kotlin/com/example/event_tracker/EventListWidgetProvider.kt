package com.example.event_tracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * Second widget: a native, text-only list of the next few events.
 *
 * Unlike EventWidgetProvider (which shows a Flutter-rendered bitmap), this one
 * builds RemoteViews directly from the "upcoming_events" JSON saved by the
 * Dart side, so the launcher's 30-minute update re-computes the countdown
 * without waking Flutter.
 */
class EventListWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val data = HomeWidgetPlugin.getData(context)
        val raw = data.getString("upcoming_events", null)

        for (appWidgetId in appWidgetIds) {
            try {
                appWidgetManager.updateAppWidget(appWidgetId, buildViews(context, raw))
            } catch (t: Throwable) {
                Log.e("EventListWidget", "Failed to update widget $appWidgetId", t)
            }
        }
    }

    private fun buildViews(context: Context, raw: String?): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.event_list_widget)
        var added = 0

        if (!raw.isNullOrEmpty()) {
            try {
                val array = JSONArray(raw)
                val count = minOf(array.length(), 5)
                for (i in 0 until count) {
                    val item = array.optJSONObject(i) ?: continue
                    val title = item.optString("title").ifEmpty { "Untitled" }
                    val date = item.optString("date")

                    val row = RemoteViews(context.packageName, R.layout.item_event_widget_row)
                    row.setTextViewText(R.id.widget_row_title, title)
                    row.setTextViewText(R.id.widget_row_subtitle, countdownLabel(date))
                    views.addView(R.id.widget_rows, row)
                    added++
                }
            } catch (t: Throwable) {
                Log.e("EventListWidget", "Could not parse upcoming_events", t)
            }
        }

        views.setViewVisibility(
            R.id.widget_list_empty,
            if (added == 0) View.VISIBLE else View.GONE
        )

        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        views.setOnClickPendingIntent(R.id.widget_list_container, pendingIntent)

        return views
    }

    private fun countdownLabel(dateStr: String): String {
        return try {
            val format = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { isLenient = false }
            val target = format.parse(dateStr) ?: return dateStr
            val today = startOfDay(Calendar.getInstance())
            val date = startOfDay(Calendar.getInstance().apply { time = target })
            val days = (date.timeInMillis - today.timeInMillis) / 86_400_000L
            when {
                days == 0L -> "Today"
                days == 1L -> "Tomorrow"
                days > 1L -> "In $days days"
                else -> "${-days} days ago"
            }
        } catch (e: Exception) {
            dateStr
        }
    }

    private fun startOfDay(calendar: Calendar): Calendar = calendar.apply {
        set(Calendar.HOUR_OF_DAY, 0)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
    }
}
