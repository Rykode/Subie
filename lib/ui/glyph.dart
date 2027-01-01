/// The app's own icons: solid and rounded.
library;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'theme.dart';

class Glyph extends StatelessWidget {
  const Glyph(this.art, {super.key, this.size = 22, this.color = ink});

  static const search = '<path d="M10.5 4.5 a6 6 0 1 0 0 12 a6 6 0 1 0 0 -12" fill="none" stroke-width="3.4"/><path d="M15.5 15.5 L20 20" fill="none" stroke-width="4"/>';
  static const bell = '<path d="M12 3 C8.3 3 6 5.8 6 9.5 V13.5 L4.4 16.3 C4 17 4.4 17.6 5.2 17.6 H18.8 C19.6 17.6 20 17 19.6 16.3 L18 13.5 V9.5 C18 5.8 15.7 3 12 3 Z" stroke-width="1.5"/><path d="M9.6 20 a2.4 2.4 0 0 0 4.8 0 Z" stroke-width="1"/>';
  static const sliders = '<path d="M4 7 H11 M4 17 H5 M13 17 H20" fill="none" stroke-width="3.2"/><circle cx="16.5" cy="7" r="4" stroke="none"/><circle cx="8.5" cy="17" r="4" stroke="none"/>';
  static const bars = '<rect x="3.1" y="10" width="4.6" height="11" rx="2.3" stroke="none"/><rect x="9.7" y="3" width="4.6" height="18" rx="2.3" stroke="none"/><rect x="16.3" y="7" width="4.6" height="14" rx="2.3" stroke="none"/>';
  static const upDown = '<path d="M12 4.5 L16.5 9.5 H7.5 Z" stroke-width="2.6"/><path d="M12 19.5 L7.5 14.5 H16.5 Z" stroke-width="2.6"/>';
  static const left = '<path d="M14.5 5.5 L8.5 12 L14.5 18.5" fill="none" stroke-width="3.6"/>';
  static const right = '<path d="M9.5 5.5 L15.5 12 L9.5 18.5" fill="none" stroke-width="3.6"/>';
  static const down = '<path d="M5.5 9 L12 15 L18.5 9" fill="none" stroke-width="3.6"/>';
  static const check = '<path d="M5 12.5 L10 17.5 L19 7.5" fill="none" stroke-width="3.8"/>';
  static const plus = '<path d="M12 5 V19 M5 12 H19" fill="none" stroke-width="4"/>';
  static const close = '<path d="M6.5 6.5 L17.5 17.5 M17.5 6.5 L6.5 17.5" fill="none" stroke-width="3.8"/>';
  static const heart = '<path d="M12 20 C7 16.5 3.5 13 3.5 9 a4.5 4.5 0 0 1 8.5 -2 a4.5 4.5 0 0 1 8.5 2 c0 4 -3.5 7.5 -8.5 11 Z" stroke-width="2"/>';

  static const pencil = '<path d="M4.5 19.5 L5.5 15 L15.5 5 L19 8.5 L9 18.5 Z" stroke-width="2.4"/>';

  /// A picture in a scanner's frame.
  static const scan = '<path d="M4 8 V6.5 a2.5 2.5 0 0 1 2.5 -2.5 H8 M16 4 H17.5 a2.5 2.5 0 0 1 2.5 2.5 V8 M20 16 V17.5 a2.5 2.5 0 0 1 -2.5 2.5 H16 M8 20 H6.5 a2.5 2.5 0 0 1 -2.5 -2.5 V16" fill="none" stroke-width="3"/><path d="M8.5 10 H15.5 M8.5 14 H12.5" fill="none" stroke-width="3"/>';

  /// What is drawn, in a 24 by 24 box.
  final String art;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="#FFFFFF" stroke="#FFFFFF" stroke-linecap="round" stroke-linejoin="round">$art</svg>',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}
