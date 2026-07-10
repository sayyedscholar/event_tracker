package com.example.event_tracker

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import android.graphics.Color
import android.graphics.BitmapFactory

class WidgetConfigActivity : Activity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID
    private lateinit var recyclerView: RecyclerView
    private lateinit var emptyView: TextView
    private lateinit var adapter: EventAdapter
    
    data class EventItem(
        val id: String,
        val title: String,
        val date: String,
        val timeInfo: String,
        val color: Int,
        val fontColor: Int?,
        val fontFamily: String?,
        val imagePath: String?,
        val backgroundImageUrl: String?,
        val updatedAt: Long
    )
    
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_widget_configure)
        
        // Set the result to CANCELED in case the user backs out
        setResult(RESULT_CANCELED)
        
        // Find the widget id from the intent
        intent.extras?.getInt(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)?.let {
            appWidgetId = it
        }
        
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        
        recyclerView = findViewById<RecyclerView>(R.id.events_recycler_view)
        emptyView = findViewById<TextView>(R.id.empty_view)
        
        recyclerView.layoutManager = LinearLayoutManager(this)
        adapter = EventAdapter(emptyList()) { event ->
            selectEvent(event)
        }
        recyclerView.adapter = adapter
        
        loadEvents()
    }
    
    private fun loadEvents() {
        val widgetData = HomeWidgetPlugin.getData(this)
        val eventsJson = widgetData.getString("all_events_data", null)
        
        if (eventsJson == null) {
            emptyView.text = "Open the Event Tracker app first to sync your events"
            emptyView.visibility = View.VISIBLE
            recyclerView.visibility = View.GONE
            return
        }
        
        try {
            val jsonArray = JSONArray(eventsJson)
            val events = mutableListOf<EventItem>()
            
            for (i in 0 until jsonArray.length()) {
                val obj = jsonArray.getJSONObject(i)
                val colorStr = obj.optString("color", "#2196F3")
                val fontColorStr = obj.optString("fontColor", null)
                val fontFamily = obj.optString("fontFamily", "Default")
                val imagePath = obj.optString("imagePath").takeIf { it.isNotEmpty() }
                val bgUrl = obj.optString("backgroundImageUrl").takeIf { it.isNotEmpty() }
                val updatedAt = obj.optLong("updatedAt", -1L)
                events.add(EventItem(
                    id = obj.getString("id"),
                    title = obj.optString("title", "Untitled"),
                    date = obj.optString("date", ""),
                    timeInfo = obj.optString("timeInfo", ""),
                    color = parseColor(colorStr),
                    fontColor = if (fontColorStr != null) parseColor(fontColorStr) else null,
                    fontFamily = fontFamily,
                    imagePath = imagePath,
                    backgroundImageUrl = bgUrl,
                    updatedAt = updatedAt
                ))
            }
            
            if (events.isEmpty()) {
                emptyView.text = "No events found. Create events in the app first."
                emptyView.visibility = View.VISIBLE
                recyclerView.visibility = View.GONE
            } else {
                emptyView.visibility = View.GONE
                recyclerView.visibility = View.VISIBLE
                adapter.updateEvents(events)
            }
        } catch (e: Exception) {
            emptyView.text = "Error loading events. Please try again."
            emptyView.visibility = View.VISIBLE
            recyclerView.visibility = View.GONE
        }
    }
    
    private fun parseColor(colorStr: String): Int {
        return try {
            Color.parseColor(colorStr)
        } catch (e: Exception) {
            Color.parseColor("#2196F3")
        }
    }
    
    private fun selectEvent(event: EventItem) {
        val widgetData = HomeWidgetPlugin.getData(this)
        val editor = widgetData.edit()
        
        // Save the selected event ID for this specific widget instance
        editor.putString("widget_event_$appWidgetId", event.id)
        
        // Add to pinned_event_ids so Flutter background tasks will refresh this event
        val pinnedCsv = widgetData.getString("pinned_event_ids", "") ?: ""
        val pinnedIds = pinnedCsv.split(",").filter { it.isNotEmpty() }.toMutableSet()
        if (pinnedIds.add(event.id)) {
            editor.putString("pinned_event_ids", pinnedIds.joinToString(","))
        }

        editor.commit()
        
        // Update the widget
        val appWidgetManager = AppWidgetManager.getInstance(this)
        val views = android.widget.RemoteViews(packageName, R.layout.event_widget)
        
        val suffix = "_${event.id}"
        
        // FIRST: Try to load FULL RENDER (with custom fonts)
        val renderedImagePath = widgetData.getString("widget_image$suffix", null)
        var fullRenderSuccess = false

        // BUG FIX: previously any cached render was trusted forever, even if
        // the event's title/color/font/image had since changed. Selecting an
        // event in the picker then just showed whatever old bitmap happened
        // to be on disk — that's the "doesn't update on selection" bug.
        // Compare the render's stamped version against the event's updatedAt;
        // a stale render is rejected so the fresh native fallback below runs
        // instead, while pinned_event_ids still queues a proper re-render.
        val renderedVersion = widgetData.getString("widget_image_version$suffix", null)?.toLongOrNull() ?: -1L
        val isStale = event.updatedAt >= 0 && renderedVersion in 0 until event.updatedAt

        if (renderedImagePath != null && renderedImagePath.isNotEmpty() && !isStale) {
            val renderedBitmap = loadImageForSelect(renderedImagePath, views)
            if (renderedBitmap != null) {
                views.setViewVisibility(R.id.event_title, View.GONE)
                views.setViewVisibility(R.id.event_time, View.GONE)
                views.setInt(R.id.widget_container, "setBackgroundColor", Color.TRANSPARENT)
                fullRenderSuccess = true
            }
        }
        
        if (!fullRenderSuccess) {
            // FALLBACK: Native rendering
            var loadedBitmap: android.graphics.Bitmap? = null
            val bgImagePath = widgetData.getString("widget_bg_image$suffix", null)
            if (bgImagePath != null && bgImagePath.isNotEmpty()) {
                try {
                    val file = File(bgImagePath)
                    if (file.exists()) {
                        val bitmap = BitmapFactory.decodeFile(file.absolutePath)
                        if (bitmap != null) {
                            views.setImageViewBitmap(R.id.widget_image, bitmap)
                            views.setViewVisibility(R.id.widget_image, View.VISIBLE)
                            loadedBitmap = bitmap
                        }
                    }
                } catch (e: Exception) {}
            }
            
            val imageLoaded = loadedBitmap != null
            val textColor = event.fontColor ?: if (imageLoaded && loadedBitmap != null) {
                val imageLuminance = calculateBitmapLuminance(loadedBitmap)
                if (imageLuminance > 0.5) Color.BLACK else Color.WHITE
            } else {
                getContrastTextColor(event.color)
            }
            
            views.setTextViewText(R.id.event_title, event.title)
            views.setTextViewText(R.id.event_time, event.timeInfo)
            views.setTextColor(R.id.event_title, textColor)
            views.setTextColor(R.id.event_time, textColor)
            views.setViewVisibility(R.id.event_title, View.VISIBLE)
            views.setViewVisibility(R.id.event_time, if (event.timeInfo.isNotEmpty()) View.VISIBLE else View.GONE)
            
            if (!imageLoaded) {
                views.setInt(R.id.widget_container, "setBackgroundColor", event.color)
                views.setViewVisibility(R.id.widget_image, View.GONE)
            } else {
                views.setInt(R.id.widget_container, "setBackgroundColor", Color.TRANSPARENT)
            }
        }
        
        appWidgetManager.updateAppWidget(appWidgetId, views)
        
        // Return the widget ID to the caller
        val resultValue = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
        setResult(RESULT_OK, resultValue)
        finish()
    }

    private fun loadImageForSelect(path: String, views: android.widget.RemoteViews): android.graphics.Bitmap? {
        return try {
            val file = File(path)
            if (file.exists()) {
                val bitmap = BitmapFactory.decodeFile(file.absolutePath)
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
    
    inner class EventAdapter(
        private var events: List<EventItem>,
        private val onSelect: (EventItem) -> Unit
    ) : RecyclerView.Adapter<EventAdapter.EventViewHolder>() {
        
        fun updateEvents(newEvents: List<EventItem>) {
            events = newEvents
            notifyDataSetChanged()
        }
        
        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): EventViewHolder {
            val view = LayoutInflater.from(parent.context)
                .inflate(R.layout.item_event_widget_config, parent, false)
            return EventViewHolder(view)
        }
        
        override fun onBindViewHolder(holder: EventViewHolder, position: Int) {
            holder.bind(events[position])
        }
        
        override fun getItemCount() = events.size
        
        inner class EventViewHolder(itemView: View) : RecyclerView.ViewHolder(itemView) {
            private val backgroundFrame: FrameLayout = itemView.findViewById(R.id.event_background)
            private val imageView: ImageView = itemView.findViewById(R.id.event_image)
            private val titleText: TextView = itemView.findViewById(R.id.event_title)
            private val dateText: TextView = itemView.findViewById(R.id.event_date)
            private val timeText: TextView = itemView.findViewById(R.id.event_time)
            private val selectButton: Button = itemView.findViewById(R.id.select_button)
            
            fun bind(event: EventItem) {
                titleText.text = event.title
                dateText.text = event.date
                timeText.text = event.timeInfo
                
                // Try to load background image from multiple sources
                var hasImage = false
                var loadedBitmap: android.graphics.Bitmap? = null
                var isFullRender = false
                
                val widgetData = HomeWidgetPlugin.getData(itemView.context)
                
                // Try FULL RENDER first (includes text and fonts)
                val fullRenderPath = widgetData.getString("widget_image_${event.id}", null)
                if (fullRenderPath != null && fullRenderPath.isNotEmpty()) {
                    try {
                        val file = File(fullRenderPath)
                        if (file.exists()) {
                            val bitmap = BitmapFactory.decodeFile(file.absolutePath)
                            if (bitmap != null) {
                                imageView.setImageBitmap(bitmap)
                                imageView.visibility = View.VISIBLE
                                hasImage = true
                                isFullRender = true
                                loadedBitmap = bitmap
                            }
                        }
                    } catch (e: Exception) {}
                }
                
                if (!isFullRender) {
                    // Try different image sources
                    val imageSources = listOfNotNull(
                        event.imagePath,
                        event.backgroundImageUrl,
                        // Also check widget cache for gallery images
                        widgetData.getString("widget_bg_image_${event.id}", null)
                    )
                    
                    for (imagePath in imageSources) {
                        if (hasImage) break
                        try {
                            val file = File(imagePath)
                            if (file.exists()) {
                                val bitmap = BitmapFactory.decodeFile(file.absolutePath)
                                if (bitmap != null) {
                                    imageView.setImageBitmap(bitmap)
                                    imageView.visibility = View.VISIBLE
                                    hasImage = true
                                    loadedBitmap = bitmap
                                }
                            }
                        } catch (e: Exception) {
                            // Ignore image loading errors
                        }
                    }
                }
                
                // Calculate text color based on background
                val textColor = event.fontColor ?: if (hasImage && loadedBitmap != null) {
                    // Analyze image brightness to choose text color
                    val imageLuminance = calculateBitmapLuminance(loadedBitmap)
                    val color = if (imageLuminance > 0.5) Color.BLACK else Color.WHITE
                    color
                } else {
                    // On solid color, use adaptive contrast
                    val calculatedColor = getContrastTextColor(event.color)
                    calculatedColor
                }
                
                // If we have a full render, we hide the native text views to avoid duplication
                if (isFullRender) {
                    titleText.visibility = View.GONE
                    dateText.visibility = View.GONE
                    timeText.visibility = View.GONE
                } else {
                    titleText.visibility = View.VISIBLE
                    dateText.visibility = View.VISIBLE
                    timeText.visibility = View.VISIBLE
                    
                    // Apply text colors
                    titleText.setTextColor(textColor)
                    dateText.setTextColor(textColor)
                    timeText.setTextColor(textColor)
                }

                selectButton.setTextColor(textColor)
                
                if (!hasImage) {
                    imageView.visibility = View.GONE
                    backgroundFrame.setBackgroundColor(event.color)
                }
                
                selectButton.setOnClickListener {
                    onSelect(event)
                }
                
                itemView.setOnClickListener {
                    onSelect(event)
                }
            }
        }
    }
    
    private fun getContrastTextColor(backgroundColor: Int): Int {
        val red = Color.red(backgroundColor)
        val green = Color.green(backgroundColor)
        val blue = Color.blue(backgroundColor)
        val r = red / 255.0
        val g = green / 255.0
        val b = blue / 255.0
        val luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        val result = if (luminance > 0.5) Color.BLACK else Color.WHITE
        return result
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
}
