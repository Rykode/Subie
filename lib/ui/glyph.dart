/// The canvas's own line icons.
library;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'theme.dart';

class Glyph extends StatelessWidget {
  const Glyph(this.path, {super.key, this.size = 22, this.color = ink, this.stroke = 2});

  static const search = 'M11 4 a7 7 0 1 0 0 14 a7 7 0 1 0 0 -14 M16 16 L20 20';
  static const bell = 'M6 16 V11 a6 6 0 0 1 12 0 V16 L19.5 18 H4.5 Z M10 21 H14';
  static const sliders = 'M4 7 H13 M19 7 H20 M16 4 a3 3 0 1 0 0 6 a3 3 0 1 0 0 -6 M4 17 H5 M11 17 H20 M8 14 a3 3 0 1 0 0 6 a3 3 0 1 0 0 -6';
  static const bars = 'M6 20 V12 M12 20 V5 M18 20 V9';
  static const upDown = 'M8 10 L12 6 L16 10 M8 14 L12 18 L16 14';
  static const left = 'M15 5 L8 12 L15 19';
  static const right = 'M9 5 L16 12 L9 19';
  static const down = 'M6 9 L12 15 L18 9';
  static const check = 'M5 12.5 L10 17.5 L19 7';
  static const plus = 'M12 5 V19 M5 12 H19';
  static const close = 'M6 6 L18 18 M18 6 L6 18';
  static const heart = 'M12 20 C7 16.5 3.5 13 3.5 9 a4.5 4.5 0 0 1 8.5 -2 a4.5 4.5 0 0 1 8.5 2 c0 4 -3.5 7.5 -8.5 11 Z';

  /// A picture in a scanner's frame.
  static const scan = 'M4 8 V6 a2 2 0 0 1 2 -2 H8 M16 4 H18 a2 2 0 0 1 2 2 V8 M20 16 V18 a2 2 0 0 1 -2 2 H16 M8 20 H6 a2 2 0 0 1 -2 -2 V16 M8 10 H16 M8 14 H13';

  final String path;
  final double size;
  final Color color;
  final double stroke;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="$stroke" stroke-linecap="round" stroke-linejoin="round"><path d="$path"/></svg>',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}
