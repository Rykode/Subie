/// The canvas's dark look. Dark only; the accent and the dark are chosen in
/// Settings.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../puff/puff.dart';
import 'feel.dart';

export '../puff/puff.dart' show corner, cornerRadius;

/// The page, its cards, what sits on them, a calendar day and an empty one.
const _darks = {
  'grey': [0xFF15171C, 0xFF1F2229, 0xFF2C303A, 0xFF1C1F25, 0xFF191B20],
  'black': [0xFF000000, 0xFF121317, 0xFF202228, 0xFF0F1013, 0xFF090A0C],
  'slate': [0xFF1E222B, 0xFF282D38, 0xFF373D4A, 0xFF252A34, 0xFF22262F],
};
/// Each accent, and what is written on it.
const accents = {
  'cobalt': (Color(0xFF4C7DFF), Color(0xFFFFFFFF)),
  'champagne': (Color(0xFFD9BC85), Color(0xFF1B1710)),
  'teal': (Color(0xFF2DB8A6), Color(0xFF04201C)),
  'violet': (Color(0xFF9D85FF), Color(0xFF150B38)),
  'coral': (Color(0xFFFF7A66), Color(0xFF2B0C07)),
};

Color bg = const Color(0xFF15171C);
Color card = const Color(0xFF1F2229);
Color raised = const Color(0xFF2C303A);
Color cell = const Color(0xFF1C1F25);
Color blankCell = const Color(0xFF191B20);
Color accent = const Color(0xFF4C7DFF);
Color onAccent = const Color(0xFFFFFFFF);
/// How the month draws a charge, and which day its weeks begin on.
String calendarStyle = 'stickers';
bool sundayFirst = false;
/// Rows of the list drawn closer.
bool compact = false;

/// A week with something due soon; amber where the accent is itself near [warm].
Color get soonBar => accent == accents['coral']!.$1 ? const Color(0xFFFFC857) : warm;
/// A week with something due later, apart from an empty one on any background.
Color get laterBar => Color.lerp(raised, ink, .28)!;

/// The week's letters, from the day it begins on.
List<String> get weekLetters => sundayFirst ? const ['S', 'M', 'T', 'W', 'T', 'F', 'S'] : const ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
/// The empty places before [month]'s first day.
int leading(DateTime month) => sundayFirst ? month.weekday % 7 : month.weekday - 1;

void applyLooks({required String accentName, required String background, required String calendar, required bool sunday, required String motion, String corners = 'soft', String density = 'comfortable', String haptics = 'on'}) {
  final chosen = accents[accentName] ?? accents['cobalt']!;
  accent = chosen.$1;
  onAccent = chosen.$2;
  final dark = _darks[background] ?? _darks['grey']!;
  bg = Color(dark[0]);
  card = Color(dark[1]);
  raised = Color(dark[2]);
  cell = Color(dark[3]);
  blankCell = Color(dark[4]);
  calendarStyle = calendar;
  sundayFirst = sunday;
  Puff.level = motion;
  Puff.roundness = const {'sharp': .3, 'round': 1.8}[corners] ?? 1;
  compact = density == 'compact';
  Buzz.on = haptics != 'off';
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light.copyWith(statusBarColor: bg, systemNavigationBarColor: bg));
}

/// The colours a list or category can be marked with.
const tintColours = {
  'red': Color(0xFFF87171),
  'amber': Color(0xFFFBBF24),
  'lime': Color(0xFFA3E635),
  'green': Color(0xFF34D399),
  'sky': Color(0xFF38BDF8),
  'purple': Color(0xFFC084FC),
  'pink': Color(0xFFF472B6),
};

const ink = Color(0xFFEDF2FF);
const soft = Color(0xFF8B93A8);
/// The names on rows, between [ink] and [soft].
const pale = Color(0xFFB4BDD1);
const danger = Color(0xFFFF8FA3);
/// Close, but nothing wrong.
const warm = Color(0xFFFF9E8A);

const font = 'Rubik';
/// Figures all one width, for columns of amounts. Not for running text: it
/// spaces brackets out too.
const figures = [FontFeature.tabularFigures()];
const bold = TextStyle(fontFamily: font, fontWeight: FontWeight.w600);
const dim = TextStyle(fontFamily: font, color: soft, fontSize: 13, fontWeight: FontWeight.w500);

ThemeData get theme => ThemeData(
  brightness: Brightness.dark,
  fontFamily: font,
  scaffoldBackgroundColor: bg,
  colorScheme: ColorScheme.dark(
    primary: accent,
    onPrimary: onAccent,
    surface: bg,
    onSurface: ink,
  ),
  splashFactory: Puff.level == 'full' ? InkRipple.splashFactory : NoSplash.splashFactory,
  pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: PuffPages()}),
  textSelectionTheme: TextSelectionThemeData(cursorColor: accent, selectionColor: accent.withAlpha(0x55), selectionHandleColor: accent),
);
