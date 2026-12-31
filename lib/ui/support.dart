/// A way to support the app: its Patreon page.
library;

import 'package:flutter/material.dart';

import 'glyph.dart';
import 'parts.dart';
import 'theme.dart';

final patreon = Uri.parse('https://www.patreon.com/cw/TheRyko');

/// The card in Settings.
class SupportCard extends StatelessWidget {
  const SupportCard({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: Text('Subie is free, with no ads. If it saves you money, you can chip in on Patreon.', style: dim),
      ),
      const SizedBox(height: 8),
      BigButton(
        'Donate',
        glyph: Glyph.heart,
        height: 48,
        radius: 16,
        fontSize: 14,
        onTap: () => openOrCopy(context, patreon),
      ),
    ],
  );
}
