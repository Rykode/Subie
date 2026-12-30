/// The canvas's dark look. Dark only.
library;

import 'package:flutter/material.dart';

const bg = Color(0xFF1C1C1E);
const card = Color(0xFF2C2C2E);
const raised = Color(0xFF38383B);
const cell = Color(0xFF262628);
const blankCell = Color(0xFF222224);
const ink = Color(0xFFF5F5F7);
const soft = Color(0xFFA1A1A8);
/// The names on rows, between [ink] and [soft].
const pale = Color(0xFFC4C4CA);
const accent = Color(0xFF5EEAD4);
const danger = Color(0xFFFFB4AB);
const onAccent = Color(0xFF10201D);
/// Close, but nothing wrong.
const warm = Color(0xFFFDBA74);

const font = 'Rubik';
/// Figures all one width, for columns of amounts. Not for running text: it
/// spaces brackets out too.
const figures = [FontFeature.tabularFigures()];
const bold = TextStyle(fontFamily: font, fontWeight: FontWeight.w600);
const dim = TextStyle(fontFamily: font, color: soft, fontSize: 13, fontWeight: FontWeight.w500);

final theme = ThemeData(
  brightness: Brightness.dark,
  fontFamily: font,
  scaffoldBackgroundColor: bg,
  colorScheme: const ColorScheme.dark(
    primary: accent,
    onPrimary: onAccent,
    surface: bg,
    onSurface: ink,
  ),
  splashFactory: InkRipple.splashFactory,
  textSelectionTheme: const TextSelectionThemeData(cursorColor: accent, selectionColor: Color(0x555EEAD4), selectionHandleColor: accent),
);
