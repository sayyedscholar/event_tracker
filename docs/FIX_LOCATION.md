# Fix Location Guide

## Quick Reference: Where the Fix Was Applied

### File
`lib/main.dart`

### Class
`_EditEventPageState`

### Method
`_updateEvent()`

### Approximate Line Numbers
**1895 - 1930**

---

## Visual Location in Code Structure

```
lib/main.dart
│
├── class EventTrackerApp (line 38)
├── class _EventTrackerAppState (line 45)
├── class _EventTrackerAppHome (line 74)
├── class AuthWrapper (line 98)
├── class LoginScreen (line 107)
├── class _LoginScreenState (line 114)
├── class EventTrackerHome (line 199)
├── class _EventTrackerHomeState (line 208)
│   ├── initState() (line 217)
│   ├── _generateColorFromText() (line 224)
│   ├── _showEventOccurrences() (line 236)
│   ├── _buildBirthdayInfoWidgets() (line 313)
│   ├── _buildEventTextStyle() (line 347)
│   ├── _importFromCalendar() (line 407)
│   ├── _addCustomEvent() (line 572)
│   ├── _editEvent() (line 583)
│   ├── _deleteEvent() (line 595)
│   ├── _bulkDelete() (line 609)
│   ├── _clearAllImportedEvents() (line 719)
│   ├── _calculateTimeSince() (line 761)
│   ├── _calculateBirthInfo() (line 794)
│   ├── _showThemeSelector() (line 847)
│   ├── _showMessage() (line 897)
│   ├── _signOut() (line 905)
│   ├── _updateWidget() (line 910)
│   ├── _showWidgetOptions() (line 967)
│   ├── _updateWidgetWithSpecificEvent() (line 1083)
│   └── build() (line 1120)
│
├── class ImportFilters (line 1443)
├── class CalendarImportDialog (line 1463)
├── class _CalendarImportDialogState (line 1477)
├── class AddEventDialog (line 1620)
├── class _AddEventDialogState (line 1634)
├── class EditEventPage (line 1775)
├── class _EditEventPageState (line 1791)
│   ├── initState() (line 1860)
│   ├── _getPreviewStyle() (line 1890)
│   ├── _buildPreviewTextStyle() (line 1932)
│   ├── _updateEvent() ⭐ FIX IS HERE (line 1890)  ← THE FIX
│   ├── _showBackgroundPicker() (line 2004)
│   ├── _buildBackgroundThumbnail() (line 2092)
│   ├── _showFontPicker() (line 2146)
│   └── build() (line 2263)
```

---

## The Exact Change

### Location Details

| Property | Value |
|----------|-------|
| **File** | `lib/main.dart` |
| **Class** | `_EditEventPageState` |
| **Method** | `_updateEvent()` |
| **Lines** | 1895 - 1930 |
| **Type** | Bug Fix |
| **Severity** | Medium (Data consistency) |

### Search Terms to Find It
- Search for: `Future<void> _updateEvent()` 
- In class: `_EditEventPageState`
- After: `_buildPreviewTextStyle()` method
- Before: `_showBackgroundPicker()` method

---

## What Changed Inside the Method

### BEFORE Structure (Line 1900)
```
_updateEvent() {
  ↓
  Firestore.update({
    'title': ...
    'date': selectedDate         ← Only this is updated
    'description': ...
    'backgroundColor': ...
    'customFontUrl': ...
    'backgroundImageUrl': ...
    'fontSize': ...
    'fontWeight': ...
    'selectedFontFamily': ...
  })
  ↓
  Pop navigation
}
```

### AFTER Structure (Line 1895)
```
_updateEvent() {
  ↓
  Create updateData = {
    'title': ...
    'date': selectedDate
    'description': ...
    'backgroundColor': ...
    'customFontUrl': ...
    'backgroundImageUrl': ...
    'fontSize': ...
    'fontWeight': ...
    'selectedFontFamily': ...
  }
  ↓
  IF is birthday event OR combined event:
    ADD 'actualDate': selectedDate  ← NEW: Also update this
  ↓
  Firestore.update(updateData)
  ↓
  Pop navigation
}
```

---

## Lines Modified Summary

### Line 1895-1930: Main Changes

| Line | Change | Reason |
|------|--------|--------|
| 1895-1905 | Create `updateData` map | Make data mutable before update |
| 1907-1911 | Add conditional check | Check if event is birthday/combined |
| 1913 | Add `actualDate` to map | Sync actualDate with date field |
| 1915-1920 | Move Firestore.update() | Use prepared updateData map |

---

## How to Locate the Fix Visually

### In VS Code:
1. Open `lib/main.dart`
2. Press `Ctrl+G` (Go to Line)
3. Type `1895`
4. You'll see the `_updateEvent()` method start
5. The new code is at lines 1907-1913:
   ```dart
   // For birthday/combined events, update actualDate...
   if (widget.eventData['isCombined'] == true ||
       widget.eventData['isBirthday'] == true) {
     updateData['actualDate'] = _selectedDate.toIso8601String();
   }
   ```

### In Android Studio/IntelliJ:
1. Open `lib/main.dart`
2. Press `Ctrl+Shift+G` (Go to Line)
3. Type `1895`
4. Same location as above

### Using Command Line (grep):
```bash
grep -n "For birthday/combined events, update actualDate" lib/main.dart
```

Output should show: `1908` or nearby

---

## Context: Related Methods

The fix is part of the event editing flow:

```
User taps "Edit" on event
         ↓
Navigator.push(EditEventPage)
         ↓
EditEventPage shown with event data
         ↓
User changes date and taps "Save Changes"
         ↓
_updateEvent() called ⭐ THIS IS WHERE FIX IS
         ↓
Firestore.update({...including actualDate now...})
         ↓
widget.onEventUpdated() called
         ↓
Navigator.pop()
         ↓
Back to home screen
         ↓
StreamBuilder receives updated event
         ↓
_buildBirthdayInfoWidgets() gets new actualDate ✅
         ↓
_calculateBirthInfo() recalculates Since/Until ✅
         ↓
UI displays correct values ✅
```

---

## Testing the Location

To verify the fix is in place:

### Step 1: Check the code exists
```bash
grep -A 5 "For birthday/combined events, update actualDate" lib/main.dart
```

Should output:
```
For birthday/combined events, update actualDate so since/until calculations refresh
if (widget.eventData['isCombined'] == true ||
    widget.eventData['isBirthday'] == true) {
  updateData['actualDate'] = _selectedDate.toIso8601String();
}
```

### Step 2: Verify no compilation errors
```bash
flutter analyze lib/main.dart
```

Should output:
```
No issues found!
```

### Step 3: Verify functionality
1. Edit a birthday event
2. Change its date
3. Save and check if Since/Until values update correctly

---

## Summary

| Item | Details |
|------|---------|
| **Fixed File** | `lib/main.dart` |
| **Fixed Class** | `_EditEventPageState` |
| **Fixed Method** | `_updateEvent()` |
| **Lines Changed** | ~1895-1930 (approx 35 lines) |
| **Key Addition** | Conditional `actualDate` update (5 lines) |
| **Affected Events** | Birthday and combined events only |
| **Breaking Changes** | None |
| **Test Coverage** | Manual verification steps provided |
