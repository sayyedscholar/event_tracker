# Font Addition Quick Reference

## 3-Step Process to Add Any Google Font

### Step 1: Add to Font List
**File:** `lib/main.dart` → `_EditEventPageState` class → `_googleFonts` list (line ~1654)

```dart
{
  'name': 'YourFontName',
  'url': 'https://fonts.googleapis.com/css2?family=YourFontName&display=swap'
},
```

### Step 2: Add to Preview Function
**File:** `lib/main.dart` → `_EditEventPageState` class → `_getPreviewStyle()` method (line ~1752)

```dart
case 'YourFontName':
  return GoogleFonts.yourFontName(
    fontSize: 13,
    color: Colors.grey[700],
  );
```

### Step 3: Add to Two Build Functions
**Location A:** `_buildEventTextStyle()` in `_EventTrackerHomeState` (line ~381)
```dart
case 'YourFontName':
  if (kDebugMode) print('✓ Applying YourFontName font');
  return GoogleFonts.yourFontName(textStyle: baseStyle);
```

**Location B:** `_buildPreviewTextStyle()` in `_EditEventPageState` (line ~1840)
```dart
case 'YourFontName':
  return GoogleFonts.yourFontName(textStyle: baseStyle);
```

## Function Name Conversion Guide

| Font Name | GoogleFonts Function |
|-----------|-------------------|
| Single word (e.g., Honk) | `GoogleFonts.honk()` |
| Two words (e.g., Great Vibes) | `GoogleFonts.greatVibes()` |
| Three+ words | camelCase all words after first |

## Common Fonts & Their Functions

```
Pacifico → GoogleFonts.pacifico()
Lobster → GoogleFonts.lobster()
Dancing Script → GoogleFonts.dancingScript()
Permanent Marker → GoogleFonts.permanentMarker()
Bonbon → GoogleFonts.bonbon()
Caveat → GoogleFonts.caveat()
Great Vibes → GoogleFonts.greatVibes()
Playfair Display → GoogleFonts.playfairDisplay()
Indie Flower → GoogleFonts.indieFlower()
Fredoka One → GoogleFonts.fredoka()
Honk → GoogleFonts.honk()
```

## Finding Google Fonts URL

1. Visit https://fonts.google.com
2. Search for your font
3. URL format: `https://fonts.googleapis.com/css2?family=FontName&display=swap`
4. Multi-word fonts: Replace spaces with `+`
   - Example: "Great Vibes" → `family=Great+Vibes`

## Example: Adding "Caveat" Font

### Step 1 - Font List:
```dart
{
  'name': 'Caveat',
  'url': 'https://fonts.googleapis.com/css2?family=Caveat&display=swap'
},
```

### Step 2 - Preview Function:
```dart
case 'Caveat':
  return GoogleFonts.caveat(
    fontSize: 13,
    color: Colors.grey[700],
  );
```

### Step 3A - _buildEventTextStyle():
```dart
case 'Caveat':
  if (kDebugMode) print('✓ Applying Caveat font');
  return GoogleFonts.caveat(textStyle: baseStyle);
```

### Step 3B - _buildPreviewTextStyle():
```dart
case 'Caveat':
  return GoogleFonts.caveat(textStyle: baseStyle);
```

## Verification Checklist

- [ ] Added entry to `_googleFonts` list
- [ ] Added case to `_getPreviewStyle()`
- [ ] Added case to `_buildEventTextStyle()` in home state
- [ ] Added case to `_buildPreviewTextStyle()` in edit state
- [ ] Function name follows camelCase convention
- [ ] No typos in font names or function names
- [ ] Tested in app by creating/editing an event

## Common Issues

| Issue | Solution |
|-------|----------|
| Font not in dropdown | Check `_googleFonts` list |
| Font not applying | Verify all 3 switch cases added |
| App crashes | Check for typos in case statements |
| Font looks wrong | Verify GoogleFonts function name |
| Font not cached | Clear app cache, rebuild |

## No Additional Dependencies Needed!

The `google_fonts` package already supports 1000+ fonts - just add the case statements!
