/// The canvas's dark look. Dark only.
library;

import 'package:flutter/material.dart';

const bg = Color(0xFF15171C);
const card = Color(0xFF1F2229);
const raised = Color(0xFF2C303A);
const cell = Color(0xFF1C1F25);
const blankCell = Color(0xFF191B20);
const ink = Color(0xFFEDF2FF);
const soft = Color(0xFF8B93A8);
/// The names on rows, between [ink] and [soft].
const pale = Color(0xFFB4BDD1);
const accent = Color(0xFF4C7DFF);
const danger = Color(0xFFFF8FA3);
const onAccent = Color(0xFFFFFFFF);
/// Close, but nothing wrong.
const warm = Color(0xFFFF9E8A);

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
  textSelectionTheme: const TextSelectionThemeData(cursorColor: accent, selectionColor: Color(0x554C7DFF), selectionHandleColor: accent),
);
