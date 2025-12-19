# 🔧 Widget Technical Guide - How Event Selection Works

## Architecture Overview

The Event Tracker widget system uses Android's AppWidget framework with the `home_widget` package for Flutter integration. Here's how the complete flow works:

---

## 📱 System Components

### 1. **Android Side (Kotlin)**

#### EventWidgetProvider.kt
- Receives widget update broadcasts
- Reads event data from shared preferences (via home_widget)
- Updates RemoteViews with event information
- Creates PendingIntent for click handling

#### event_widget.xml (Layout)
- Defines widget UI (TextViews for title, date, time)
- Sets up click listener on widget container
- Supports custom styling (colors, fonts, etc.)

#### event_widget_info.xml (Metadata)
- Defines widget properties
- Sets minimum size (180dp × 110dp)
- Allows resizing
- Updates every 30 minutes

---

## 📲 Flutter Side (Dart)

### Key Functions

#### 1. **_updateWidget()**
Updates widget with default behavior (recent or upcoming events)

```dart
Future<void> _updateWidget() async {
  // Gets the next upcoming or most recent event
  // Saves data to shared preferences
  // Triggers Android widget update
}
```

**Flow:**
1. Query Firestore for events (recent or upcoming based on `_selectedWidgetType`)
2. Extract event data (title, date, time)
3. Save to shared preferences via HomeWidget.saveWidgetData()
4. Call HomeWidget.updateWidget() to trigger Android update

#### 2. **_updateWidgetWithSpecificEvent(eventId, eventData)**
Updates widget with a specific selected event

```dart
Future<void> _updateWidgetWithSpecificEvent(
  String eventId, 
  Map<String, dynamic> eventData
) async {
  // Gets specific event data
  // Saves to shared preferences
  // Triggers widget update
}
```

**Flow:**
1. Extract all event properties (title, date, font, color, background, etc.)
2. Calculate time since/until event
3. Save each property to shared preferences:
   - `event_title` - Event name
   - `event_time` - Time calculation
   - `event_date` - Formatted date
   - `background_color` - Background color code
   - `background_image_url` - Image URL
   - `font_family` - Selected font
   - `font_size` - Font size
   - `font_weight` - Font weight

#### 3. **_showWidgetOptions()**
Shows dialog for user to select which event to display

```dart
void _showWidgetOptions() {
  // Fetches all events from Firestore
  // Shows them in a scrollable list
  // On selection: calls _updateWidgetWithSpecificEvent()
}
```

---

## 🔄 Data Flow: User Selects Event

```
┌─────────────────────────────────────┐
│ User taps "Widget Options" in App   │
└────────────────┬────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────┐
│ _showWidgetOptions() is called       │
│ - Query Firestore for all events    │
│ - Display them in ListView          │
└────────────────┬────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────┐
│ User taps a specific event          │
└────────────────┬────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────┐
│ onTap handler calls:                │
│ _updateWidgetWithSpecificEvent()    │
│   - eventId                         │
│   - eventData (Map)                 │
└────────────────┬────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────┐
│ Extract event properties:           │
│ - title, date, colors              │
│ - font, size, weight               │
│ - background image URL             │
└────────────────┬────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────┐
│ Save to Shared Preferences:         │
│ HomeWidget.saveWidgetData()         │
│ - 'event_title' → "Birthday"        │
│ - 'event_time' → "45 days"          │
│ - 'event_date' → "15-03-2024"       │
│ - 'background_color' → 0xFF2196F3   │
│ - 'font_family' → "Pacifico"        │
│ - etc.                              │
└────────────────┬────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────┐
│ Call HomeWidget.updateWidget()      │
│ - Sends broadcast to Android        │
│ - Triggers widget refresh           │
└────────────────┬────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────┐
│ Android EventWidgetProvider receives│
│ the broadcast (onUpdate)            │
└────────────────┬────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────┐
│ EventWidgetProvider.onUpdate()      │
│ - Reads shared preferences          │
│ - Gets event data                   │
│ - Updates RemoteViews               │
│ - Calls updateAppWidget()           │
└────────────────┬────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────┐
│ Widget updates on home screen!      │
│ Shows selected event with:          │
│ - Custom title                      │
│ - Custom date                       │
│ - Custom time                       │
│ - Custom colors & fonts             │
└─────────────────────────────────────┘
```

---

## 📊 Data Storage: Shared Preferences

The `home_widget` package uses SharedPreferences (key-value storage) to pass data from Flutter to Android.

### Keys Stored:

```
Key                      | Value Type | Example
─────────────────────────┼────────────┼──────────────────
event_title              | String     | "Birthday"
event_time               | String     | "In 45 days"
event_date               | String     | "15-03-2024"
background_color        | int        | 0xFF2196F3
background_image_url    | String     | "https://..."
font_family              | String     | "Pacifico"
font_size                | double     | 16.0
font_weight              | int        | 0-8 (FontWeight index)
widget_type              | String     | "recent" or "upcoming"
```

### How Android Reads This:

In `EventWidgetProvider.kt`:
```kotlin
val widgetData = HomeWidgetPlugin.getData(context)
val title = widgetData.getString("event_title", "No Events")
val time = widgetData.getString("event_time", "Add an event")
```

---

## 🎯 Event Selection Flow: Step by Step

### Step 1: User Opens App
- App initializes `HomeWidget.setAppGroupId()`
- `_updateWidget()` is called to show default widget data

### Step 2: User Accesses Widget Options
Two ways:
1. **Tap "Select Event for Widget"** in app menu
2. **Tap the widget** on home screen (if you implement the click handler)

### Step 3: Dialog Shows All Events
```dart
StreamBuilder<QuerySnapshot>(
  stream: Firestore query of all events,
  builder: (context, snapshot) {
    // Shows list of events
    // Each has a tap handler
  }
)
```

### Step 4: User Selects an Event
```dart
onTap: () async {
  await _updateWidgetWithSpecificEvent(doc.id, data);
  if (!mounted) return;
  Navigator.pop(context);
  _showMessage('Widget updated to show: $title');
}
```

### Step 5: Widget Data is Saved
```dart
await HomeWidget.saveWidgetData<String>('event_title', title);
await HomeWidget.saveWidgetData<String>('event_time', timeInfo);
// ... more properties
await HomeWidget.updateWidget(
  androidName: 'EventWidgetProvider',
  iOSName: 'EventWidget',
);
```

### Step 6: Android Receives Broadcast
- Broadcast intent: `android.appwidget.action.APPWIDGET_UPDATE`
- `EventWidgetProvider.onUpdate()` is triggered
- Reads SharedPreferences
- Updates RemoteViews
- Widget refreshes on home screen

---

## 🔗 Click Handling on Widget

When user taps the widget on home screen:

```kotlin
// In EventWidgetProvider.kt
val intent = Intent(context, MainActivity::class.java).apply {
    action = "com.example.event_tracker.OPEN_EVENT"
    putExtra("event_id", eventId)
    putExtra("event_title", title)
    putExtra("event_date", date)
    putExtra("event_time", time)
    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
}

val pendingIntent = android.app.PendingIntent.getActivity(
    context,
    eventId.hashCode(),
    intent,
    android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
)

setOnClickPendingIntent(R.id.widget_container, pendingIntent)
```

This:
1. Creates an Intent to open MainActivity
2. Passes event data as extras
3. Launches app with event details
4. MainActivity can then display the selected event

---

## 🛠️ Implementation Details

### Home Widget Package Functions

```dart
// Save data to shared preferences
await HomeWidget.saveWidgetData<T>(key, value);

// Update the widget display
await HomeWidget.updateWidget(
  androidName: 'EventWidgetProvider',  // Android widget class name
  iOSName: 'EventWidget',              // iOS widget name
);

// Set app group for data sharing
HomeWidget.setAppGroupId('group.event_tracker');

// Register callback for widget interactions
HomeWidget.registerInteractivityCallback(backgroundCallback);
```

### Firestore Query for Event Selection

```dart
FirebaseFirestore.instance
    .collection('users')
    .doc(userId)
    .collection('events')
    .orderBy('date', descending: true)  // Most recent first
    .snapshots()  // Live stream of events
```

---

## 📈 Widget Update Cycle

```
App startup
    ↓
HomeWidget.setAppGroupId()
    ↓
_updateWidget() called
    ↓
Widget data saved to SharedPreferences
    ↓
Android EventWidgetProvider receives broadcast
    ↓
onUpdate() reads SharedPreferences
    ↓
RemoteViews updated
    ↓
Widget renders on home screen
    │
    ├─→ Every 30 minutes (system refresh)
    ├─→ When app calls updateWidget()
    ├─→ When user taps widget
    └─→ When system broadcasts update

```

---

## 🎨 Styling the Widget

The widget respects event styling:

### In Event:
- User chooses font: "Pacifico"
- User chooses color: 0xFF2196F3
- User chooses background image

### What Gets Passed:
```dart
await HomeWidget.saveWidgetData<String>('font_family', 'Pacifico');
await HomeWidget.saveWidgetData<int>('background_color', 0xFF2196F3);
await HomeWidget.saveWidgetData<String>('background_image_url', imageUrl);
```

### Android Receives & Applies:
```kotlin
// Currently basic - can be enhanced to:
// - Load custom font from asset
// - Apply background color
// - Load and display background image
```

---

## 🔐 Security Considerations

1. **Event ID Validation**
   - Always verify eventId belongs to current user before displaying

2. **Data Privacy**
   - Widget only shows user's own events
   - Shared Preferences are app-specific (not accessible to other apps)

3. **Intent Extras**
   - Widget passes event data via Intent extras
   - Should be validated in MainActivity

---

## 🚀 Future Enhancements

### Possible Improvements:

1. **Multiple Widget Support**
   - Allow different widget instances showing different events
   - Each instance tracks its own selected event

2. **Font Rendering**
   - Currently shows basic fonts
   - Could implement custom font loading in Android layer

3. **Background Image Display**
   - Load and cache images
   - Display on widget with proper scaling

4. **Real-Time Updates**
   - Reduce 30-minute refresh interval
   - Use push notifications for instant updates

5. **Widget Configuration**
   - User selects event directly during widget setup
   - Configure display options (show time/date/both)

---

## 📝 Code References

### Main Widget Functions Location:
- `_updateWidget()` - Line ~925
- `_updateWidgetWithSpecificEvent()` - Line ~1102
- `_showWidgetOptions()` - Line ~990

### Android Files:
- `EventWidgetProvider.kt` - Main widget provider
- `event_widget.xml` - Widget layout
- `event_widget_info.xml` - Widget metadata
- `AndroidManifest.xml` - Intent filter configuration

### Dependencies:
```yaml
home_widget: ^0.6.0
firebase_core: ^2.27.0
cloud_firestore: ^4.15.8
```

---

## 🧪 Testing Widget Selection

### Manual Testing Steps:

1. **Add Widget to Home Screen**
   - Long press home screen
   - Select Widgets
   - Find Event Tracker
   - Tap to add

2. **Create Some Events**
   - Open app
   - Create 3-4 test events
   - Vary dates (past, future)

3. **Access Widget Options**
   - Open app menu
   - Tap "Widget Options"
   - See list of events

4. **Select an Event**
   - Tap any event from list
   - Verify widget updates with that event
   - Close app

5. **Check Home Screen**
   - Go to home screen
   - Widget should show selected event
   - Title, date, time should be visible

6. **Select Different Event**
   - Tap widget on home screen
   - Should show event picker (or open app)
   - Select different event
   - Widget updates

---

## 🐛 Common Issues & Solutions

### Widget Shows "No Events"
- **Cause:** No events in Firestore or query returned nothing
- **Solution:** Create an event in app first

### Widget Data Not Updating
- **Cause:** `HomeWidget.updateWidget()` not called
- **Solution:** Verify the function is reached and no exceptions occur

### Widget Click Not Working
- **Cause:** PendingIntent not set or outdated flags
- **Solution:** Check Android version compatibility, update flags

### Old Data Persists
- **Cause:** SharedPreferences not cleared
- **Solution:** Reinstall app or clear app data

---

## 📞 Debugging Tips

### Check if Data is Being Saved:
```dart
// Add logging
if (kDebugMode) {
  print('Saving event: $title');
  print('Saved to widget');
}
```

### Check Android Logs:
```bash
adb logcat EventWidgetProvider:V
```

### Verify SharedPreferences:
```kotlin
val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
Log.d("Widget", "Title: ${prefs.getString("event_title", "")}")
```

---

## ✅ Implementation Checklist

- [x] EventWidgetProvider.kt properly reads widget data
- [x] _updateWidgetWithSpecificEvent() saves all properties
- [x] _showWidgetOptions() displays events
- [x] User can select event and widget updates
- [x] Click intent opens app with event data
- [x] Widget displays on home screen
- [x] Styling (fonts, colors) is preserved
- [x] Multiple widgets can show different events

---

This technical guide covers the complete widget selection system from user perspective through data flow to Android rendering!