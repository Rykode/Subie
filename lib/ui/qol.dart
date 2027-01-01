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

/// One figure under the bar.
typedef Fact = ({String value, String label, Color color});

/// What is paid, what is close and the budget, in one card with one bar.
class SummaryCard extends StatelessWidget {
  SummaryCard({super.key, required this.facts, this.fraction, this.weeks, Color? color}) : color = color ?? accent;

  /// A colour for each week, in place of one bar filling.
  final List<Color>? weeks;

  final List<Fact> facts;

  /// How full the bar is; no bar without it.
  final double? fraction;
  final Color color;

  // One run of text each, so a figure and its word sit on one line.
  Widget _fact(Fact f) => MergeSemantics(
    child: Text.rich(TextSpan(children: [
      TextSpan(text: f.value, style: bold.copyWith(fontSize: 14, color: f.color, fontFeatures: figures)),
      TextSpan(text: '  ${f.label}', style: dim),
    ])),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (weeks case final parts?) ...[
            ExcludeSemantics(
              child: Row(
                spacing: 3,
                children: [
                  for (final c in parts)
                    Expanded(child: _Week(c)),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ] else if (fraction case final full?) ...[
            ClipRRect(
              borderRadius: corner(4),
              child: SizedBox(
                height: 4,
                child: ColoredBox(
                  color: raised,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: full.clamp(0, 1).toDouble()),
                    duration: Puff.off(context) ? Duration.zero : Puff.reveal,
                    curve: Puff.expo,
                    builder: (_, v, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: v, heightFactor: 1, child: ColoredBox(color: color)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          // A line each when they don't fit side by side.
          Wrap(alignment: facts.length == 1 ? WrapAlignment.center : WrapAlignment.spaceBetween, spacing: 16, runSpacing: 4, children: [for (final f in facts) _fact(f)]),
        ],
      ),
    );
  }
}

/// One week of the month's bar. A new colour fills it from the left.
class _Week extends StatefulWidget {
  const _Week(this.color);

  final Color color;

  @override
  State<_Week> createState() => _WeekState();
}

class _WeekState extends State<_Week> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, duration: Puff.quick, value: 1);
  late var _was = widget.color;

  @override
  void didUpdateWidget(_Week old) {
    super.didUpdateWidget(old);
    if (old.color == widget.color) return;
    _was = old.color;
    Puff.off(context) ? _time.value = 1 : _time.forward(from: 0);
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: corner(3),
    child: SizedBox(
      height: 6,
      child: ColoredBox(
        color: _was,
        child: AnimatedBuilder(
          animation: _time,
          builder: (_, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: Puff.glideCurve.transform(_time.value), heightFactor: 1, child: ColoredBox(color: widget.color)),
        ),
      ),
    ),
  );
}

/// Any month of any year, without swiping there one at a time.
class MonthPicker extends StatefulWidget {
  const MonthPicker({super.key, required this.shown, required this.now, this.costly});

  /// The months of a year to mark with a dot.
  final Set<int> Function(int year)? costly;

  final DateTime shown;
  final DateTime now;

  @override
  State<MonthPicker> createState() => _MonthPickerState();
}

class _MonthPickerState extends State<MonthPicker> {
  late var _year = widget.shown.year;
  final _dear = <int, Set<int>>{};

  void _pick(DateTime month) => Navigator.pop(context, month);

  Widget _month(int m) {
    final on = widget.shown == DateTime(_year, m);
    final current = widget.now.year == _year && widget.now.month == m;
    final dear = widget.costly != null && _dear.putIfAbsent(_year, () => widget.costly!(_year)).contains(m);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Semantics(
          selected: on,
          child: Press(
            onTap: () => _pick(DateTime(_year, m)),
            label: '${months[m - 1]} $_year${dear ? ', costs more than usual' : ''}',
            radius: 8,
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? accent : raised,
                borderRadius: corner(8),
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
                    radius: 12,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: card, borderRadius: corner(12)),
                      child: ExcludeSemantics(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ServiceIcon(iconFor(n), name: n, size: 20),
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
