# Birthday Date Update Fix

## Problem
When updating the date of a birthday/anniversary event, the "Since" and "Until" values in the event list were not refreshing. They would continue to show the old calculated values even though the date was updated in Firestore.

## Root Cause
The application stores two date fields for birthday events:
- `date`: The displayed date in the list
- `actualDate`: The date used for "Since" and "Until" calculations in the `_calculateBirthInfo()` method

When the `_updateEvent()` method in `EditEventPageState` was called, it only updated the `date` field, not the `actualDate` field. Since the calculations depend on `actualDate`, the old values persisted.

## Solution
Modified the `_updateEvent()` method to conditionally update both `date` and `actualDate` fields for birthday and combined events:

```dart
// For birthday/combined events, update actualDate so since/until calculations refresh
if (widget.eventData['isCombined'] == true ||
    widget.eventData['isBirthday'] == true) {
  updateData['actualDate'] = _selectedDate.toIso8601String();
}
```

This ensures that when a user updates the date of a birthday event:
1. The `date` field is updated (displayed in the list)
2. The `actualDate` field is also updated (used for calculations)
3. The next time the event is displayed, `_calculateBirthInfo()` uses the new date
4. The "Since" and "Until" values recalculate correctly

## Files Modified
- `lib/main.dart` - Updated `_updateEvent()` method in `_EditEventPageState` class

## How It Works
1. User edits an event date via `EditEventPage`
2. User presses "Save Changes"
3. `_updateEvent()` creates an update map with the new date
4. For birthday events, it also adds `actualDate` to the update map
5. Firestore updates both fields
6. The `StreamBuilder` in the home screen receives the updated data
7. `_buildBirthdayInfoWidgets()` calls `_calculateBirthInfo()` with the new `actualDate`
8. The "Since" and "Until" values display correctly

## Testing
To verify the fix:
1. Create or edit a birthday event with an old date
2. Check the "Since" and "Until" values displayed
3. Edit the event and change the date
4. Save the changes
5. The "Since" and "Until" values should immediately update to reflect the new date