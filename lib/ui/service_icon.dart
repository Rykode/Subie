/// The drawn service icons, the same as on the design canvas.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../puff/puff.dart' show corner;
import 'package:flutter_svg/flutter_svg.dart';

import '../data/logos.dart';

class Service {
  const Service(this.name, this.category, this.tile, this.glyph);
  final String name;
  final String category;
  final Color tile;
  final String glyph;
}

const services = <String, Service>{
  'netflix': Service('Netflix', 'Entertainment', Color(0xFF000000), '''<path d="M14 10h6l6 17V10h6v26h-6l-6-17v17h-6z" fill="#E50914"/>'''),
  'spotify': Service('Spotify', 'Entertainment', Color(0xFF000000), '''<circle cx="23" cy="23" r="15" fill="#1ED760"/><g fill="none" stroke="#000000" stroke-linecap="round"><path d="M14 18c6-2 13-1.500 18 1.500" stroke-width="3"/><path d="M15 24c5-1.500 11-1 15 1.500" stroke-width="2.500"/><path d="M16 29.500c4-1 9-.700 12 1.200" stroke-width="2"/></g>'''),
  'youtube': Service('YouTube', 'Entertainment', Color(0xFFFFFFFF), '''<rect x="8" y="13" width="30" height="21" rx="6" fill="#FF0000"/><path d="M20 18.500l9 5-9 5z" fill="#FFFFFF"/>'''),
  'gym': Service('Gym', 'Health', Color(0xFFC2410C), '''<g fill="#FFFFFF"><rect x="8" y="17" width="6" height="12" rx="3"/><rect x="13" y="12" width="7" height="22" rx="3.5"/><rect x="26" y="12" width="7" height="22" rx="3.5"/><rect x="32" y="17" width="6" height="12" rx="3"/><rect x="18" y="20" width="10" height="6"/></g>'''),
  'internet': Service('Internet', 'Utilities', Color(0xFF1D4ED8), '''<path d="M10 19c8-8 18-8 26 0 M16 26c4-4 10-4 14 0" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/><circle cx="23" cy="33" r="4" fill="#FFFFFF"/>'''),
  'cloud': Service('Cloud storage', 'Storage', Color(0xFF0E7490), '''<path d="M15 33h17a7 7 0 0 0 0-14 10 10 0 0 0-19-1.500 8 8 0 0 0 2 15.500z" fill="#FFFFFF" stroke="#FFFFFF" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>'''),
  'ai': Service('AI assistant', 'Work', Color(0xFF52525B), '''<path d="M21 9c1.500 8 5 11.500 13 13-8 1.500-11.500 5-13 13-1.500-8-5-11.500-13-13 8-1.500 11.500-5 13-13z M34 8c.6 3.200 2 4.600 5 5-3 .600-4.400 2-5 5-.6-3-2-4.400-5-5 3-.400 4.400-1.800 5-5z" fill="#FFFFFF" stroke="#FFFFFF" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>'''),
  'domain': Service('Web domain', 'Work', Color(0xFF3F6212), '''<circle cx="23" cy="23" r="15" fill="#FFFFFF"/><path d="M9 23h28 M23 9c-8 8-8 20 0 28 M23 9c8 8 8 20 0 28" fill="none" stroke="#3F6212" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>'''),
  'photos': Service('Photo backup', 'Storage', Color(0xFF6D28D9), '''<rect x="9" y="11" width="28" height="24" rx="6" fill="#FFFFFF"/><path d="M12 30l8-8 6 6 3-3 5 5" fill="none" stroke="#6D28D9" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/><circle cx="29" cy="18" r="3" fill="#6D28D9"/>'''),
  'design': Service('Design app', 'Work', Color(0xFFA21CAF), '''<path d="M23 9l10 17-6 10h-8l-6-10z" fill="#FFFFFF" stroke="#FFFFFF" stroke-width="4" stroke-linejoin="round" stroke-linecap="round"/><path d="M23 9v13" fill="none" stroke="#A21CAF" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/><circle cx="23" cy="25" r="3.5" fill="#A21CAF"/>'''),
  'other': Service('Other', 'Entertainment', Color(0xFF3F3F46), '''<path d="M11 11h13l12 12-13 13-12-12z" fill="#FFFFFF" stroke="#FFFFFF" stroke-width="5" stroke-linejoin="round" stroke-linecap="round"/><circle cx="18" cy="18" r="3.5" fill="#3F3F46"/>'''),
};

// Words in a name that pick an icon. The first hit wins.
const _words = <String, String>{
  'netflix': 'netflix',
  'spotify': 'spotify',
  'youtube': 'youtube|you tube|yt premium',
  'photos': 'photo',
  'design': 'design|figma|canva|adobe',
  'ai': 'ai|chatgpt|claude|gemini|copilot|midjourney|openai',
  'domain': 'domain|hosting|website',
  'cloud': 'cloud|icloud|drive|dropbox|onedrive|google one|storage',
  'internet': 'internet|wifi|wi-fi|broadband|fiber|fibre',
  'gym': 'gym|fitness',
};

/// The icon for what someone typed as a name; 'other' when nothing fits.
String iconFor(String name) {
  final texts = [for (final v in nameVariants(name)) v.toLowerCase()];
  for (final e in _words.entries) {
    final word = RegExp('\\b(${e.value})s?\\b');
    if (texts.any(word.hasMatch)) return e.key;
  }
  return 'other';
}

/// Tiles for the ones with no drawing, dark enough for a white letter.
const _letterTiles = [Color(0xFF2563EB), Color(0xFF0F766E), Color(0xFF7C3AED), Color(0xFFBE185D), Color(0xFFB45309), Color(0xFF4D7C0F)];

/// The first letter of a name, or nothing where none would show.
String letterOf(String name) {
  // Past spaces, direction marks and the fillers that would leave a blank tile.
  final shows = RegExp(r'[\p{L}\p{N}\p{S}\p{P}]', unicode: true);
  const fillers = {'\u115F', '\u1160', '\u3164', '\uFFA0', '\u2800'};
  for (final c in name.characters) {
    if (shows.hasMatch(c) && !fillers.contains(c)) return c.toUpperCase();
  }
  return '';
}

/// Always the same for one letter, so it holds still while a name is typed.
Color letterTile(String letter) => _letterTiles[letter.codeUnits.fold(0, (a, b) => a + b) % _letterTiles.length];

class ServiceIcon extends StatelessWidget {
  const ServiceIcon(this.icon, {super.key, required this.size, this.glyphOnly = false, this.logo, this.name});

  /// Gives a service with no drawing or logo its own letter and colour.
  final String? name;

  /// A fetched app icon, shown instead of the drawn one.
  final String? logo;

  // Decoded once, so the image cache sees the same bytes each build.
  static final _decoded = <String, Uint8List>{};

  final String icon;
  final double size;

  /// Just the mark, for half of a split day.
  final bool glyphOnly;

  @override
  Widget build(BuildContext context) {
    final fetched = logo;
    if (fetched != null && fetched.isNotEmpty) {
      return ClipRRect(
        borderRadius: corner(size * .18),
        child: Image.memory(
          _decoded[fetched] ??= base64Decode(fetched),
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => ServiceIcon(icon, name: name, size: size),
        ),
      );
    }
    final s = services[icon] ?? services['other']!;
    final called = name;
    final letter = called == null || s != services['other'] || glyphOnly ? '' : letterOf(called);
    if (letter.isNotEmpty) {
      // The name is beside it, so a screen reader needn't hear its first letter.
      return ExcludeSemantics(child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: letterTile(letter), borderRadius: corner(size * .18)),
        child: Text(letter, textScaler: TextScaler.noScaling, style: TextStyle(fontFamily: 'Rubik', fontWeight: FontWeight.w600, fontSize: size * .5, height: 1.1, color: Colors.white)),
      ));
    }
    final art = SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="${glyphOnly ? '6 6 34 34' : '0 0 46 46'}">${s.glyph}</svg>',
      width: size,
      height: size,
    );
    if (glyphOnly) return art;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: s.tile,
        borderRadius: corner(size * .18),
        border: Border.all(color: const Color(0x24FFFFFF)),
      ),
      child: art,
    );
  }
}
