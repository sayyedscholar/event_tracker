import 'package:flutter/material.dart';

/// Shared constants for the Event Tracker application
class AppConstants {
  // Color options for events
  static const List<Color> colorOptions = [
    Colors.blue,
    Colors.red,
    Colors.green,
    Colors.orange,
    Colors.purple,
    Colors.teal,
    Colors.pink,
    Colors.amber,
  ];

  // Sample background images
  static const List<String> sampleBackgrounds = [
    'https://images.unsplash.com/photo-1579546929518-9e396f3cc809?w=400',
    'https://images.unsplash.com/photo-1557683316-973673baf926?w=400',
    'https://images.unsplash.com/photo-1558591710-4b4a1ae0f04d?w=400',
    'https://images.unsplash.com/photo-1534796636912-3b95b3ab5986?w=400',
    'https://images.unsplash.com/photo-1513002749550-c59d786b8e6c?w=400',
  ];

  // Popular Google Fonts (Quick Access)
  static const List<Map<String, String>> googleFonts = [
    {
      'name': 'Pacifico',
      'url': 'https://fonts.googleapis.com/css2?family=Pacifico&display=swap'
    },
    {
      'name': 'Lobster',
      'url': 'https://fonts.googleapis.com/css2?family=Lobster&display=swap'
    },
    {
      'name': 'Dancing Script',
      'url':
          'https://fonts.googleapis.com/css2?family=Dancing+Script&display=swap'
    },
    {
      'name': 'Permanent Marker',
      'url':
          'https://fonts.googleapis.com/css2?family=Permanent+Marker&display=swap'
    },
    {
      'name': 'Bonbon',
      'url': 'https://fonts.googleapis.com/css2?family=Bonbon&display=swap'
    },
    {
      'name': 'Caveat',
      'url': 'https://fonts.googleapis.com/css2?family=Caveat&display=swap'
    },
    {
      'name': 'Great Vibes',
      'url': 'https://fonts.googleapis.com/css2?family=Great+Vibes&display=swap'
    },
    {
      'name': 'Playfair Display',
      'url':
          'https://fonts.googleapis.com/css2?family=Playfair+Display&display=swap'
    },
    {
      'name': 'Indie Flower',
      'url':
          'https://fonts.googleapis.com/css2?family=Indie+Flower&display=swap'
    },
    {
      'name': 'Fredoka One',
      'url': 'https://fonts.googleapis.com/css2?family=Fredoka+One&display=swap'
    },
  ];

  // All available Google Fonts (searchable database)
  static const List<Map<String, String>> allGoogleFonts = [
    // Quick Access Fonts
    {
      'name': 'Pacifico',
      'url': 'https://fonts.googleapis.com/css2?family=Pacifico&display=swap'
    },
    {
      'name': 'Lobster',
      'url': 'https://fonts.googleapis.com/css2?family=Lobster&display=swap'
    },
    {
      'name': 'Dancing Script',
      'url':
          'https://fonts.googleapis.com/css2?family=Dancing+Script&display=swap'
    },
    {
      'name': 'Permanent Marker',
      'url':
          'https://fonts.googleapis.com/css2?family=Permanent+Marker&display=swap'
    },
    {
      'name': 'Bonbon',
      'url': 'https://fonts.googleapis.com/css2?family=Bonbon&display=swap'
    },
    {
      'name': 'Caveat',
      'url': 'https://fonts.googleapis.com/css2?family=Caveat&display=swap'
    },
    {
      'name': 'Great Vibes',
      'url': 'https://fonts.googleapis.com/css2?family=Great+Vibes&display=swap'
    },
    {
      'name': 'Playfair Display',
      'url':
          'https://fonts.googleapis.com/css2?family=Playfair+Display&display=swap'
    },
    {
      'name': 'Indie Flower',
      'url':
          'https://fonts.googleapis.com/css2?family=Indie+Flower&display=swap'
    },
    {
      'name': 'Fredoka One',
      'url': 'https://fonts.googleapis.com/css2?family=Fredoka+One&display=swap'
    },
    {
      'name': 'Honk',
      'url': 'https://fonts.googleapis.com/css2?family=Honk&display=swap'
    },
    // Additional Popular Fonts
    {
      'name': 'Roboto',
      'url': 'https://fonts.googleapis.com/css2?family=Roboto&display=swap'
    },
    {
      'name': 'Open Sans',
      'url': 'https://fonts.googleapis.com/css2?family=Open+Sans&display=swap'
    },
    {
      'name': 'Lato',
      'url': 'https://fonts.googleapis.com/css2?family=Lato&display=swap'
    },
    {
      'name': 'Raleway',
      'url': 'https://fonts.googleapis.com/css2?family=Raleway&display=swap'
    },
    {
      'name': 'Montserrat',
      'url': 'https://fonts.googleapis.com/css2?family=Montserrat&display=swap'
    },
    {
      'name': 'Ubuntu',
      'url': 'https://fonts.googleapis.com/css2?family=Ubuntu&display=swap'
    },
    {
      'name': 'Poppins',
      'url': 'https://fonts.googleapis.com/css2?family=Poppins&display=swap'
    },
    {
      'name': 'Oswald',
      'url': 'https://fonts.googleapis.com/css2?family=Oswald&display=swap'
    },
    {
      'name': 'Quicksand',
      'url': 'https://fonts.googleapis.com/css2?family=Quicksand&display=swap'
    },
    // Display Fonts
    {
      'name': 'Abril Fatface',
      'url':
          'https://fonts.googleapis.com/css2?family=Abril+Fatface&display=swap'
    },
    {
      'name': 'Bebas Neue',
      'url': 'https://fonts.googleapis.com/css2?family=Bebas+Neue&display=swap'
    },
    {
      'name': 'Bitter',
      'url': 'https://fonts.googleapis.com/css2?family=Bitter&display=swap'
    },
    {
      'name': 'Cormorant Garamond',
      'url':
          'https://fonts.googleapis.com/css2?family=Cormorant+Garamond&display=swap'
    },
    {
      'name': 'EB Garamond',
      'url': 'https://fonts.googleapis.com/css2?family=EB+Garamond&display=swap'
    },
    {
      'name': 'Cinzel',
      'url': 'https://fonts.googleapis.com/css2?family=Cinzel&display=swap'
    },
    {
      'name': 'Righteous',
      'url': 'https://fonts.googleapis.com/css2?family=Righteous&display=swap'
    },
    {
      'name': 'Bangers',
      'url': 'https://fonts.googleapis.com/css2?family=Bangers&display=swap'
    },
    {
      'name': 'Fredoka',
      'url': 'https://fonts.googleapis.com/css2?family=Fredoka&display=swap'
    },
    {
      'name': 'Varela Round',
      'url':
          'https://fonts.googleapis.com/css2?family=Varela+Round&display=swap'
    },
    // Handwriting & Script Fonts
    {
      'name': 'Allura',
      'url': 'https://fonts.googleapis.com/css2?family=Allura&display=swap'
    },
    {
      'name': 'Arizonia',
      'url': 'https://fonts.googleapis.com/css2?family=Arizonia&display=swap'
    },
    {
      'name': 'Cookie',
      'url': 'https://fonts.googleapis.com/css2?family=Cookie&display=swap'
    },
    {
      'name': 'Damion',
      'url': 'https://fonts.googleapis.com/css2?family=Damion&display=swap'
    },
    {
      'name': 'Satisfy',
      'url': 'https://fonts.googleapis.com/css2?family=Satisfy&display=swap'
    },
    {
      'name': 'Parisienne',
      'url': 'https://fonts.googleapis.com/css2?family=Parisienne&display=swap'
    },
    {
      'name': 'Tangerine',
      'url': 'https://fonts.googleapis.com/css2?family=Tangerine&display=swap'
    },
    {
      'name': 'Dawning of a New Day',
      'url':
          'https://fonts.googleapis.com/css2?family=Dawning+of+a+New+Day&display=swap'
    },
    {
      'name': 'Gloria Hallelujah',
      'url':
          'https://fonts.googleapis.com/css2?family=Gloria+Hallelujah&display=swap'
    },
    {
      'name': 'Handlee',
      'url': 'https://fonts.googleapis.com/css2?family=Handlee&display=swap'
    },
    // Fun & Playful Fonts
    {
      'name': 'Chewy',
      'url': 'https://fonts.googleapis.com/css2?family=Chewy&display=swap'
    },
    {
      'name': 'Kranky',
      'url': 'https://fonts.googleapis.com/css2?family=Kranky&display=swap'
    },
    {
      'name': 'Comfortaa',
      'url': 'https://fonts.googleapis.com/css2?family=Comfortaa&display=swap'
    },
    {
      'name': 'Baloo 2',
      'url': 'https://fonts.googleapis.com/css2?family=Baloo+2&display=swap'
    },
    {
      'name': 'Exo',
      'url': 'https://fonts.googleapis.com/css2?family=Exo&display=swap'
    },
    {
      'name': 'Space Mono',
      'url': 'https://fonts.googleapis.com/css2?family=Space+Mono&display=swap'
    },
    {
      'name': 'Inconsolata',
      'url': 'https://fonts.googleapis.com/css2?family=Inconsolata&display=swap'
    },
    // Minimalist Fonts
    {
      'name': 'DM Sans',
      'url': 'https://fonts.googleapis.com/css2?family=DM+Sans&display=swap'
    },
    {
      'name': 'Inter',
      'url': 'https://fonts.googleapis.com/css2?family=Inter&display=swap'
    },
    {
      'name': 'IBM Plex Sans',
      'url':
          'https://fonts.googleapis.com/css2?family=IBM+Plex+Sans&display=swap'
    },
    {
      'name': 'Lora',
      'url': 'https://fonts.googleapis.com/css2?family=Lora&display=swap'
    },
    {
      'name': 'Merriweather',
      'url':
          'https://fonts.googleapis.com/css2?family=Merriweather&display=swap'
    },
  ];

  // Google Fonts directory URL
  static const String googleFontsDirectoryUrl = 'https://fonts.google.com/';
}
