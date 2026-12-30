/// The month's progress, the month picker and name suggestions.
library;

import 'package:flutter/material.dart';

import '../data/subscription.dart';
import '../puff/puff.dart';
import 'glyph.dart';
import 'parts.dart';
import 'service_icon.dart';
import 'kit.dart';
import 'theme.dart';

/// How much of the month has been paid. With a budget on show there is a bar
/// already, so this is only the words.
class PaidLine extends StatelessWidget {
  const PaidLine({super.key, required this.paid, required this.total, required this.bar});

  final int paid;
  final int total;
  final bool bar;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(40, 12, 40, 0),
    child: Column(
      children: [
        if (bar) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              width: double.infinity,
              height: 6,
              child: ColoredBox(
                color: const Color(0x1FFFFFFF),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: (paid / total).clamp(0, 1).toDouble()),
                  duration: Puff.off(context) ? Duration.zero : Puff.reveal,
                  curve: Puff.expo,
                  builder: (_, v, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: v, heightFactor: 1, child: const ColoredBox(color: accent)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          '${rupees(paid)} of ${rupees(total)} paid'.replaceAll('Rs ', 'Rs\u00a0'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: soft, fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ],
    ),
  );
}

/// Any month of any year, without swiping there one at a time.
class MonthPicker extends StatefulWidget {
  const MonthPicker({super.key, required this.shown, required this.now});

  final DateTime shown;
  final DateTime now;

  @override
  State<MonthPicker> createState() => _MonthPickerState();
}

class _MonthPickerState extends State<MonthPicker> {
  late var _year = widget.shown.year;

  void _pick(DateTime month) => Navigator.pop(context, month);

  Widget _month(int m) {
    final on = widget.shown == DateTime(_year, m);
    final current = widget.now.year == _year && widget.now.month == m;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Semantics(
          selected: on,
          child: Press(
            onTap: () => _pick(DateTime(_year, m)),
            label: '${months[m - 1]} $_year',
            radius: 12,
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? accent : raised,
                borderRadius: BorderRadius.circular(12),
                border: current && !on ? Border.all(color: ink, width: 2) : null,
              ),
              child: ExcludeSemantics(
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(months[m - 1].substring(0, 3), style: bold.copyWith(fontSize: 14, color: on ? onAccent : ink))),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PuffDialog(
    title: 'Choose a month',
    head: Row(
      children: [
        IconTap(Glyph.left, 'Previous year', _year > 2000 ? () => setState(() => _year--) : null, size: 18),
        Expanded(child: Text('$_year', textAlign: TextAlign.center, style: bold.copyWith(fontSize: 20, color: ink))),
        IconTap(Glyph.right, 'Next year', _year < 2100 ? () => setState(() => _year++) : null, size: 18),
      ],
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var row = 0; row < 4; row++) Row(children: [for (var i = 1; i <= 3; i++) _month(row * 3 + i)]),
      ],
    ),
    actions: [
      ('Cancel', () => Navigator.pop(context), Kind.plain),
      ('This month', () => _pick(DateTime(widget.now.year, widget.now.month)), Kind.plain),
    ],
  );
}

/// Names only: what each one costs is for whoever pays it to say.
const _known = [
  'Netflix', 'Spotify', 'YouTube Premium', 'Disney+', 'Amazon Prime', 'iCloud+', 'Google One', 'Apple Music',
  'ChatGPT Plus', 'Claude Pro', 'Microsoft 365', 'Adobe Creative Cloud', 'Canva Pro', 'Figma', 'Dropbox',
  'GitHub Copilot', 'Notion', 'Discord Nitro', 'Telegram Premium', 'Snapchat+', 'LinkedIn Premium', 'Duolingo',
  'NordVPN', 'ExpressVPN', 'Xbox Game Pass', 'PlayStation Plus', 'Steam', 'Crunchyroll', 'Tamasha', 'Zoom',
  'Midjourney', 'Cursor', 'Gemini Advanced', 'X Premium', 'Audible', 'Kindle Unlimited', 'Gym', 'Internet',
  'Mobile package', 'Electricity',
];

/// Up to four names that begin, or have a word that begins, as typed.
List<String> suggestions(String typed) {
  final asked = typed.trim().toLowerCase();
  if (asked.length < 2) return const [];
  bool starts(String name) => name.toLowerCase().startsWith(asked) || name.toLowerCase().split(' ').any((w) => w.startsWith(asked));
  return [for (final n in _known) if (n.toLowerCase() != asked && starts(n)) n].take(4).toList();
}

class NameSuggestions extends StatelessWidget {
  const NameSuggestions({super.key, required this.name, required this.focus, required this.onPick});

  final TextEditingController name;
  final FocusNode focus;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([name, focus]),
    builder: (context, _) {
      final found = focus.hasFocus ? suggestions(name.text) : const <String>[];
      final chips = SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, n) in found.indexed)
                Reveal(
                  key: ValueKey(n),
                  index: i,
                  rise: 8,
                  child: Press(
                    onTap: () => onPick(n),
                    label: n,
                    radius: 22,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(22)),
                      child: ExcludeSemantics(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ServiceIcon(iconFor(n), size: 20),
                            const SizedBox(width: 8),
                            Flexible(child: Text(n, style: bold.copyWith(fontSize: 13))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      );
      // With motion off there is nothing to animate, and a zero length throws.
      return Puff.off(context) ? chips : AnimatedSize(duration: Puff.glide, curve: Puff.glideCurve, alignment: Alignment.topCenter, child: chips);
    },
  );
}
