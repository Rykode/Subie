/// Ways to support the app: a page to open and a bank account to copy.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/links.dart';
import '../puff/puff.dart';
import 'glyph.dart';
import 'parts.dart';
import 'theme.dart';

/// What is left empty is left out, and with nothing at all so is the card.
/// Everyone who has the app can read these. The IBAN is put in when the app is
/// built (SUBIE_IBAN), so it is not in the source.
var donation = (patreon: 'https://www.patreon.com/cw/TheRyko', iban: const String.fromEnvironment('SUBIE_IBAN'), holder: '', bank: 'NayaPay');

/// The page as a web address, or null: typed with or without https.
Uri? get _page => webLink(donation.patreon);

/// Copied without the gaps banks print, or the dashes some add.
String get _iban => donation.iban.replaceAll(RegExp(r'[\s-]'), '');

bool get canDonate => _page != null || _iban.isNotEmpty;

/// The card in Settings.
class SupportCard extends StatelessWidget {
  const SupportCard({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: Text('Subie is free, with no ads. If it saves you money, you can chip in.', style: dim),
      ),
      const SizedBox(height: 8),
      BigButton(
        'Donate',
        glyph: Glyph.heart,
        height: 48,
        radius: 16,
        fontSize: 14,
        onTap: () => showPuffSheet<void>(context, (_) => const SupportSheet()),
      ),
    ],
  );
}

class SupportSheet extends StatefulWidget {
  const SupportSheet({super.key});

  @override
  State<SupportSheet> createState() => _SupportSheetState();
}

class _SupportSheetState extends State<SupportSheet> {
  /// Said on the row that was tapped, so it is in sight at any text size.
  var _copied = false;
  Timer? _back;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _iban));
    HapticFeedback.selectionClick();
    if (!mounted) return;
    setState(() => _copied = true);
    _back?.cancel();
    _back = Timer(const Duration(seconds: 3), () => setState(() => _copied = false));
  }

  /// A link that won't open takes the clipboard, so the IBAN is not on it.
  void _open(Uri page) {
    _back?.cancel();
    setState(() => _copied = false);
    openOrCopy(context, page);
  }

  @override
  void dispose() {
    _back?.cancel();
    super.dispose();
  }

  Widget _row(int index, String title, List<String> lines, String glyph, String label, VoidCallback onTap, {bool said = false}) => Reveal(
    index: index,
    rise: 8,
    scale: 1,
    child: Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        container: true,
        liveRegion: said,
        child: Press(
        onTap: onTap,
        label: label,
        radius: 16,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: raised, borderRadius: BorderRadius.circular(16)),
          child: ExcludeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: bold.copyWith(fontSize: 14)),
                      for (final line in lines) Text(line, style: dim.copyWith(fontFeatures: figures)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedSwitcher(
                  duration: Puff.off(context) ? Duration.zero : Puff.glide,
                  transitionBuilder: (child, time) => ScaleTransition(scale: time, child: child),
                  child: Glyph(glyph, key: ValueKey(glyph), size: 18, color: accent),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final printed = _iban.replaceAllMapped(RegExp('.{4}(?=.)'), (m) => '${m[0]} ');
    final account = [donation.holder, donation.bank].where((s) => s.isNotEmpty).join(', ');
    return Floating(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Grip(),
          const SizedBox(height: 8),
          const SheetTitle('Support Subie'),
          const Text('Any amount helps. Nothing in the app is locked behind it.', style: dim),
          const SizedBox(height: 8),
          if (page != null)
            _row(0, 'Patreon', const ['Opens in your browser'], Glyph.out, 'Support on Patreon', () => _open(page)),
          if (_iban.isNotEmpty)
            _row(
              1,
              _copied ? 'IBAN copied' : 'Bank transfer',
              [if (account.isNotEmpty) account, printed],
              _copied ? Glyph.check : Glyph.copy,
              _copied ? 'IBAN copied' : ['Copy IBAN', if (account.isNotEmpty) account, printed].join(', '),
              _copy,
              said: _copied,
            ),
        ],
      ),
    );
  }
}
