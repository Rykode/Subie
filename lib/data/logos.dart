/// Real app icons, looked up by name in Apple's public App Store search.
/// The name typed is sent to Apple; nothing else is.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// The icon for [name] as base64, or null. Tests replace it.
Future<String?> Function(String name) findLogo = _fromAppStore;

/// How wide a saved logo is, read from a PNG's or a JPEG's own header.
int? logoWidth(String? logo) {
  if (logo == null || logo.isEmpty) return null;
  try {
    final b = base64Decode(logo);
    if (b.length > 24 && b[0] == 0x89 && b[1] == 0x50) return (b[16] << 24) | (b[17] << 16) | (b[18] << 8) | b[19];
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
    for (var i = 2; i + 9 < b.length && b[i] == 0xFF;) {
      final marker = b[i + 1];
      // A start of frame, which carries the size.
      if (marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC) return (b[i + 7] << 8) | b[i + 8];
      i += 2 + ((b[i + 2] << 8) | b[i + 3]);
    }
  } on FormatException {
    // Not a picture.
  }
  return null;
}

/// Names too general to have one right logo.
const _generic = {
  'gym', 'fitness', 'internet', 'wifi', 'wi fi', 'broadband', 'cloud', 'cloud storage', 'storage', 'ai',
  'domain', 'hosting', 'website', 'photo', 'photos', 'photo backup', 'design', 'rent', 'water',
  'electricity', 'gas', 'phone', 'mobile', 'insurance', 'other',
};

String _words(String v) => v.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

String _squash(String v) => _words(v).replaceAll(' ', '');

/// Words for a plan, not the app: "Discord Nitro" is Discord's icon.
const _plans = 'nitro|premium|plus|pro|family|basic|standard|student|duo|individual|membership|subscription|plan|game ?pass|annual|monthly|yearly';
final _spacedPlans = RegExp('( ($_plans))+\$');
final _joinedPlans = RegExp('($_plans)+\$');

/// The ways a typed name might have been meant: as typed, with joined words
/// split at the capitals ("DiscordNitro"), and without the plan words, spaced
/// or not ("discordnitro").
List<String> nameVariants(String name) {
  final split = name
      .replaceAllMapped(RegExp(r'([a-z0-9])(?=[A-Z])'), (m) => '${m[1]} ')
      .replaceAllMapped(RegExp(r'([A-Z])(?=[A-Z][a-z])'), (m) => '${m[1]} ');
  final out = <String>[name.trim()];
  void add(String v) {
    if (v.length >= 3 && !out.any((o) => o.toLowerCase() == v.toLowerCase())) out.add(v);
  }

  add(split.trim());
  add(_words(split).replaceFirst(_spacedPlans, ''));
  add(_squash(name).replaceFirst(_joinedPlans, ''));
  return out;
}

/// Whether it is worth asking about [name].
bool searchable(String name) {
  final words = _words(name);
  return words.length >= 3 && !_generic.contains(words);
}

/// The artwork of the first result whose title starts with the whole words
/// typed, spaced or run together, so "Canva" doesn't become "Canvas". The
/// likeliest reading of the name is tried first.
String? pickArtwork(String name, List<Object?> results) {
  for (final v in nameVariants(name)) {
    if (!searchable(v)) continue;
    final art = _match(_squash(v), results);
    if (art != null) return art;
  }
  return null;
}

String? _match(String wanted, List<Object?> results) {
  for (final r in results.whereType<Map<Object?, Object?>>()) {
    final title = r['trackName'];
    final art = r['artworkUrl100'];
    if (title is! String || art is! String) continue;
    final uri = Uri.tryParse(art);
    if (uri == null || uri.scheme != 'https' || !uri.host.endsWith('.mzstatic.com')) continue;
    // The part before a colon or dash is the name; the rest is a slogan.
    var start = '';
    for (final word in _words(title.split(RegExp(r':| - | – ')).first).split(' ')) {
      start += word;
      if (start == wanted) return art;
      if (start.length >= wanted.length) break;
    }
  }
  return null;
}

Future<Uint8List> _get(HttpClient client, Uri uri) async {
  final response = await (await client.getUrl(uri)).close();
  if (response.statusCode != 200) throw HttpException('${response.statusCode}', uri: uri);
  final bytes = BytesBuilder();
  await for (final chunk in response) {
    bytes.add(chunk);
    if (bytes.length > 500000) throw HttpException('Too large', uri: uri);
  }
  return bytes.takeBytes();
}

Future<String?> _fromAppStore(String name) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    Future<String?> look() async {
      for (final term in nameVariants(name)) {
        if (!searchable(term)) continue;
        final search = Uri.https('itunes.apple.com', '/search', {
          'media': 'software',
          'limit': '8',
          'country': 'us',
          'term': term,
        });
        final found = jsonDecode(utf8.decode(await _get(client, search))) as Map;
        final art = pickArtwork(name, found['results'] as List);
        // The store lists a 100px picture; the same one is there at 256.
        if (art != null) return base64Encode(await _get(client, Uri.parse(art.replaceFirst('100x100', '256x256'))));
      }
      return null;
    }

    return await look().timeout(const Duration(seconds: 10));
  } catch (e) {
    debugPrint('No logo for that name: $e');
    return null;
  } finally {
    client.close(force: true);
  }
}
