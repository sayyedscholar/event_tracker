# Before and After Comparison

## The Issue
When updating a birthday event's date, the "Since" and "Until" values weren't refreshing because `actualDate` wasn't being updated.

---

## BEFORE (Broken)

```dart
Future<void> _updateEvent() async {
  if (_titleController.text.isEmpty) return;

  setState(() => _isLoading = true);

  final userId = FirebaseAuth.instance.currentUser?.uid;
  if (userId == null) return;

  try {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('events')
        .doc(widget.eventId)
        .update({
      'title': _titleController.text,
      'date': _selectedDate.toIso8601String(),
      // ❌ PROBLEM: actualDate is NOT updated!
      // This causes _calculateBirthInfo() to use stale data
      'description': _descriptionController.text.isEmpty
          ? null
          : _descriptionController.text,
      'backgroundColor': _selectedColor.toARGB32(),
      'customFontUrl': _customFontUrl,
      'backgroundImageUrl': _backgroundImageUrl,
      'fontSize': _fontSize,
      'fontWeight': _fontWeight.index,
      'selectedFontFamily': _selectedFontFamily,
    });

    widget.onEventUpdated();
    if (mounted) Navigator.pop(context);
  } catch (e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error updating event: $e')),
      );
    }
  }

  if (mounted) setState(() => _isLoading = false);
}
```

### What happens with BEFORE version:
```
User edits date: 1990-05-15 → 1992-03-20
            ↓
_updateEvent() updates 'date' field only
            ↓
'actualDate' stays as 1990-05-15
            ↓
_calculateBirthInfo(actualDate) uses 1990-05-15 ❌
            ↓
Since: 34 years, 7 months (WRONG - should use 1992 date)
Until: 32 days (WRONG - should use 1992 date)
```

---

## AFTER (Fixed)

```dart
Future<void> _updateEvent() async {
  if (_titleController.text.isEmpty) return;

  setState(() => _isLoading = true);

  final userId = FirebaseAuth.instance.currentUser?.uid;
  if (userId == null) return;

  try {
    // ✅ Prepare update data as a map first
    final updateData = {
      'title': _titleController.text,
      'date': _selectedDate.toIso8601String(),
      'description': _descriptionController.text.isEmpty
          ? null
          : _descriptionController.text,
      'backgroundColor': _selectedColor.toARGB32(),
      'customFontUrl': _customFontUrl,
      'backgroundImageUrl': _backgroundImageUrl,
      'fontSize': _fontSize,
      'fontWeight': _fontWeight.index,
      'selectedFontFamily': _selectedFontFamily,
    };

    // ✅ For birthday/combined events, also update actualDate
    if (widget.eventData['isCombined'] == true ||
        widget.eventData['isBirthday'] == true) {
      updateData['actualDate'] = _selectedDate.toIso8601String();
    }

    // ✅ Update with the complete data map
    await FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('events')
        .doc(widget.eventId)
        .update(updateData);

    widget.onEventUpdated();
    if (mounted) Navigator.pop(context);
  } catch (e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error updating event: $e')),
      );
    }
  }

  if (mounted) setState(() => _isLoading = false);
}
```

### What happens with AFTER version:
```
User edits date: 1990-05-15 → 1992-03-20
            ↓
_updateEvent() checks if event is birthday/combined
            ↓
YES → Add 'actualDate' to update map
            ↓
Update BOTH 'date' and 'actualDate' to 1992-03-20
            ↓
_calculateBirthInfo(1992-03-20) uses new date ✅
            ↓
Since: 32 years, 8 months (CORRECT!)
Until: 115 days (CORRECT!)
```

---

## Key Difference

| Aspect | Before | After |
|--------|--------|-------|
| **Update 'date' field** | ✅ Yes | ✅ Yes |
| **Update 'actualDate' field** | ❌ No | ✅ Yes (for birthday events) |
| **_calculateBirthInfo() receives** | Stale date ❌ | Current date ✅ |
| **Since/Until calculations** | Wrong ❌ | Correct ✅ |
| **User experience** | Confusing - date changes but since/until don't | Intuitive - all values update together ✅ |

---

## Related Code Flow

### In _buildBirthdayInfoWidgets() (called when rendering event):
```dart
List<Widget> _buildBirthdayInfoWidgets(Map<String, dynamic> eventData) {
  final actualDateStr = eventData['actualDate'] as String?;
  if (actualDateStr == null) return [];

  try {
    final actualDate = DateTime.parse(actualDateStr);
    final birthInfo = _calculateBirthInfo(actualDate); // Uses actualDate for calculations
    // ...
  }
}
```

### In _calculateBirthInfo() (performs calculations):
```dart
Map<String, String> _calculateBirthInfo(DateTime birthDate) {
  final now = DateTime.now();

  // Time since birth calculation
  final timeSinceBirth = now.difference(birthDate);
  final yearsSince = timeSinceBirth.inDays ~/ 365;
  // ...
  
  // Time until next birthday calculation
  final nextBirthdayDate = DateTime(
    now.year,
    birthDate.month,
    birthDate.day,
  );
  // ...
}
```

Now that `actualDate` is properly updated, these calculations always have the correct date!