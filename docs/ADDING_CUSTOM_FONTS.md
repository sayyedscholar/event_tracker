# Adding Custom Google Fonts to Event Tracker

This guide explains how to add new Google Fonts to your Event Tracker app. The app uses the `google_fonts` package which supports 1000+ fonts from Google Fonts.

## Quick Start Example: Adding "Honk" Font

### Step 1: Add Font to the Fonts List

In `lib/main.dart`, find the `_EditEventPageState` class and locate the `_googleFonts` list (around line 1654):

```dart
final List<Map<String, String>> _googleFonts = [
  {
    'name': 'Pacifico',
    'url': 'https://fonts.googleapis.com/css2?family=Pacifico&display=swap'
  },
  // ... other fonts ...
  {
    'name': 'Honk',
    'url': 'https://fonts.googleapis.com/css2?family=Honk&display=swap'
  },
];
```

### Step 2: Add Font Case to Preview Style Function

Find the `_getPreviewStyle()` method (around line 1752) and add:

```dart
case 'Honk':
  return GoogleFonts.honk(
    fontSize: 13,
    color: Colors.grey[700],
  );
```

### Step 3: Add Font Case to Main Build Style Function

Find the `_buildEventTextStyle()` method in `_EventTrackerHomeState` (around line 381) and add:

```dart
case 'Honk':
  if (kDebugMode) print('✓ Applying Honk font');
  return GoogleFonts.honk(textStyle: baseStyle);
```

### Step 4: Add Font Case to Preview Builder

Find the `_buildPreviewTextStyle()` method (around line 1840) and add:

```dart
case 'Honk':
  return GoogleFonts.honk(textStyle: baseStyle);
```

## How It Works

1. **Font List** - The `_googleFonts` list defines available fonts with their names and Google Fonts URLs
2. **Preview Function** - Shows how the font looks in the font picker dropdown
3. **Build Functions** - Apply the font when rendering event text in the UI
4. **Google Fonts Package** - The `google_fonts` package automatically downloads and caches fonts

## Finding Google Font Function Names

The `google_fonts` package converts font names to camelCase function names:

| Font Name | Function Name |
|-----------|---------------|
| Pacifico | `GoogleFonts.pacifico()` |
| Lobster | `GoogleFonts.lobster()` |
| Dancing Script | `GoogleFonts.dancingScript()` |
| Permanent Marker | `GoogleFonts.permanentMarker()` |
| Great Vibes | `GoogleFonts.greatVibes()` |
| Playfair Display | `GoogleFonts.playfairDisplay()` |
| Indie Flower | `GoogleFonts.indieFlower()` |
| Fredoka One | `GoogleFonts.fredoka()` |
| Honk | `GoogleFonts.honk()` |

**Note:** Multi-word font names use camelCase (first word lowercase, subsequent words capitalized).

## Getting Google Fonts URLs

For any font from Google Fonts:

1. Go to https://fonts.google.com
2. Find your desired font
3. The URL format is: `https://fonts.googleapis.com/css2?family=FontName&display=swap`
4. For multi-word names, replace spaces with `+`: `family=Great+Vibes`

## Currently Supported Fonts

- Pacifico
- Lobster
- Dancing Script
- Permanent Marker
- Bonbon
- Caveat
- Great Vibes
- Playfair Display
- Indie Flower
- Fredoka One
- Honk

## Adding Multiple Fonts at Once

You can add multiple fonts in one go by adding them all to the `_googleFonts` list, then updating all three switch statements with the corresponding cases.

## Removing a Font

To remove a font, delete its entry from:
1. `_googleFonts` list
2. `_getPreviewStyle()` case
3. `_buildEventTextStyle()` case (in _EventTrackerHomeState)
4. `_buildPreviewTextStyle()` case (in _EditEventPageState)

## Font Performance

The `google_fonts` package:
- **Caches fonts** - Downloaded fonts are cached locally after first use
- **Lazy loads** - Fonts are downloaded only when used
- **Handles fallbacks** - If a font fails to load, it gracefully falls back to system fonts

## Debugging Font Issues

If a font doesn't appear:

1. **Check the function name** - Make sure it matches the camelCase convention
2. **Check for typos** - Font names are case-sensitive in switch statements
3. **Enable debug logging** - The app prints debug messages when fonts are applied:
   ```
   ✓ Applying Honk font
   ```
4. **Check Firebase data** - Ensure the font name is saved correctly in Firestore

## Custom Font Weights

You can combine fonts with different weights:

```dart
GoogleFonts.honk(
  textStyle: baseStyle,
  fontWeight: FontWeight.bold,
)
```

## Styling Options

When applying fonts, you can customize:

```dart
GoogleFonts.honk(
  textStyle: TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.bold,
    color: Colors.white,
    letterSpacing: 1.0,
    height: 1.5,
  ),
)
```

## Troubleshooting

### Font not showing up in dropdown?
- Make sure you added it to the `_googleFonts` list

### Font not applying when selected?
- Check all three switch statements have the case added
- Verify the GoogleFonts function name is correct

### Font looks blurry?
- This might be a rendering issue; try specifying explicit fontSize
- Clear app cache and rebuild

### App crashes when selecting font?
- Check for typos in the switch case
- Verify the GoogleFonts function exists for that font

## Best Practices

1. **Test new fonts** - Preview the font before adding to production
2. **Keep list organized** - Sort fonts alphabetically for easy maintenance
3. **Document changes** - Comment when adding experimental fonts
4. **Monitor performance** - Too many fonts can increase app size
5. **Use consistent naming** - Keep font names exactly as they appear on Google Fonts

## Resources

- [Google Fonts](https://fonts.google.com)
- [google_fonts Package](https://pub.dev/packages/google_fonts)
- [Flutter Text Styling](https://flutter.dev/docs/development/ui/widgets/text)