/// Rows, buttons and drawer frames used on more than one screen.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/links.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'glyph.dart';
import 'kit.dart';
import 'service_icon.dart';
import 'theme.dart';
import 'feel.dart';

class SubRow extends StatelessWidget {
  const SubRow(this.sub, {super.key, required this.rates, required this.note, required this.onTap, this.inSheet = false, this.on, this.onLongPress, this.picked, this.soon = false, this.marks = const []});

  /// The colours of its list and category, where they have one.
  final List<String> marks;

  /// Charged within the week, so the note is said in a warmer colour.
  final bool soon;

  final VoidCallback? onLongPress;

  /// Whether it is chosen, while several are being picked; null otherwise.
  final bool? picked;

  /// The day whose charge is shown; now if none.
  final DateTime? on;

  final Subscription sub;
  final Rates rates;
  final String note;
  final VoidCallback onTap;

  /// Taller and see-through, as in the day drawer.
  final bool inSheet;

  @override
  Widget build(BuildContext context) {
    final cost = on == null ? (amount: sub.share, currency: sub.currency) : sub.priceOn(on!);
    final free = sub.trial && cost.amount == 0;
    final price = free ? 'Free' : money(cost.amount, cost.currency);
    final pkr = free || cost.currency == home ? null : toHome(cost.amount, cost.currency, rates);
    final converted = pkr == null ? null : '≈ ${money(pkr)}';
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 4 : 8),
      child: Press(
        onTap: () {
          takeFlight(sub.id, context);
          onTap();
        },
        onLongPress: onLongPress,
        label: '${picked == null ? '' : picked! ? 'Selected, ' : 'Not selected, '}${sub.name}, ${sub.about.isEmpty ? '' : '${sub.about}, '}$note, $price${converted == null ? '' : ', $converted'}',
        radius: inSheet ? 8 : 10,
        child: Ink(
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16, vertical: compact ? 4 : 8),
          decoration: BoxDecoration(
            color: picked == true ? accent.withAlpha(0x33) : inSheet ? const Color(0x12FFFFFF) : card,
            borderRadius: corner(inSheet ? 8 : 10),
          ),
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 44 : inSheet ? 52 : 48),
              child: Row(
                children: [
                  if (picked == true)
                    Container(width: compact ? 32 : 40, height: compact ? 32 : 40, alignment: Alignment.center, decoration: BoxDecoration(color: accent, borderRadius: corner(8)), child: Glyph(Glyph.check, size: 20, color: onAccent))
                  else
                    Flies(id: sub.id, place: context, child: ServiceIcon(sub.icon, logo: sub.logo, name: sub.name, size: compact ? 32 : 40)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(child: Text(sub.name, style: bold.copyWith(fontSize: 16), overflow: TextOverflow.ellipsis)),
                            for (final mark in marks)
                              Container(
                                width: 8,
                                height: 8,
                                margin: const EdgeInsets.only(left: 6),
                                decoration: BoxDecoration(color: tintColours[mark], shape: BoxShape.circle),
                              ),
                          ],
                        ),
                        if (sub.about.isNotEmpty) Text(sub.about, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: pale, fontSize: 13, fontWeight: FontWeight.w500)),
                        Text(note, style: dim.copyWith(fontSize: 13, color: soon ? warm : soft)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Shrinks rather than overflows at large text sizes.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .32),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(price, style: bold.copyWith(fontSize: 16, fontFeatures: figures)),
                      if (converted != null) Text(converted, style: dim.copyWith(fontSize: 13)),
                    ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Monthly · today", "Trial ends 24 Jan", "Paused".
String rowNote(Subscription s, DateTime today) {
  if (s.cancelled != null) return 'Cancelled';
  if (s.paused) return 'Paused';
  final next = s.next(today);
  if (next == null) return 'Ended';
  // Only while something is still to be charged to it, as the reminder has it.
  if (s.cardRunsOut(today) case final last? when s.next(DateTime(last.year, last.month)) != null) return last.isBefore(today) ? 'Card expired' : 'Card expires ${shortDate(last)}';
  if (s.trial && next == s.first) return 'Trial ends ${_when(next, today)}';
  return '${cycleName(s)} · ${_when(next, today)}';
}

int _daysTo(DateTime d, DateTime today) => (d.difference(today).inHours / 24).round();

/// Counted while it is close, dated once it isn't.
String _when(DateTime d, DateTime today) => switch (_daysTo(d, today)) {
  0 => 'today',
  1 => 'tomorrow',
  > 1 && <= 6 && final days => 'in $days days',
  _ => shortDate(d),
};

/// Still to be charged today or in the six days after, as the total above counts.
bool chargesSoon(Subscription s, DateTime today) {
  if (s.cancelled != null || s.paused) return false;
  final next = s.next(today);
  return next != null && !s.isPaid(next) && _daysTo(next, today) <= 6;
}

String cycleName(Subscription s) => switch (s.cycle) {
  Cycle.monthly => 'Monthly',
  Cycle.yearly => 'Yearly',
  Cycle.once => 'One-time',
  Cycle.custom => 'Every ${s.everyDays} days',
};

/// A wide button. The canvas uses teal, grey and white ones.
class BigButton extends StatelessWidget {
  BigButton(
    this.text, {
    super.key,
    required this.onTap,
    this.glyph,
    Color? color,
    Color? textColor,
    this.height = 60,
    this.radius = 10,
    this.fontSize = 16,
    this.shadow = false,
    this.said,
  }) : color = color ?? accent,
       textColor = textColor ?? onAccent;

  /// What a screen reader hears, when the words shown are cut short.
  final String? said;

  final String text;
  final VoidCallback onTap;
  final String? glyph;
  final Color color;
  final Color textColor;
  final double height;
  final double radius;
  final double fontSize;
  final bool shadow;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: said ?? text,
    radius: radius,
    shadow: shadow ? const [BoxShadow(color: Color(0x80000000), blurRadius: 28, offset: Offset(0, 10))] : null,
    child: Ink(
      height: height,
      decoration: BoxDecoration(color: color, borderRadius: corner(radius)),
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (glyph != null) ...[
              Glyph(glyph!, size: 20, color: textColor),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: bold.copyWith(color: textColor, fontSize: fontSize))),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Actions that belong together, as rows of one card.
class ActionRows extends StatelessWidget {
  const ActionRows(this.rows, {super.key, this.radius = 8});

  /// The box round these less the space to it, so the corners run together.
  final double radius;

  /// What each row says, what it does, and its colour.
  final List<(String, VoidCallback, Color)> rows;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: corner(radius)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, thickness: 1, indent: 16, endIndent: 16, color: Color(0x14FFFFFF)),
          Press(
            key: ValueKey(rows[i].$1),
            onTap: () {
              // The rows may be different ones once it has run.
              holdTaps();
              rows[i].$2();
            },
            label: rows[i].$1,
            radius: radius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ExcludeSemantics(child: Text(rows[i].$1, style: bold.copyWith(fontSize: 14, color: rows[i].$3))),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Lets what scrolls under a header fade out instead of being cut off.
class FadeTop extends StatelessWidget {
  const FadeTop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (box) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: const [Color(0x00000000), Color(0xFF000000)],
      stops: [0, (20 / box.height).clamp(0.0, 1.0)],
    ).createShader(box),
    child: child,
  );
}

/// A bare 44 point icon button.
class IconTap extends StatelessWidget {
  const IconTap(this.path, this.label, this.onTap, {super.key, this.size = 22, this.fill});

  final String path;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final Color? fill;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    radius: 8,
    child: Ink(
      width: 44,
      height: 44,
      decoration: BoxDecoration(color: fill, borderRadius: corner(8)),
      child: Center(child: Glyph(path, size: size, color: onTap == null ? raised : ink)),
    ),
  );
}

/// A rounded pill, 44 high.
class Pill extends StatelessWidget {
  Pill({super.key, required this.label, required this.child, required this.onTap, Color? color}) : color = color ?? card;

  final String label;
  final Widget child;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    radius: 12,
    child: Ink(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(color: color, borderRadius: corner(12)),
      child: ExcludeSemantics(child: Center(widthFactor: 1, child: child)),
    ),
  );
}

/// Off the phone, or with no browser, the address is copied instead.
Future<void> openOrCopy(BuildContext context, Uri link) async {
  try {
    await openLink(link);
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: '$link'));
    if (!context.mounted) return;
    await showPuffDialog<void>(
      context,
      (context) => PuffDialog(
        title: "Couldn't open it",
        content: Text('The link is copied:\n$link'),
        actions: [('OK', () => Navigator.pop(context), Kind.main)],
      ),
    );
  }
}

/// What came of something asked for in Settings.
class Said extends StatelessWidget {
  const Said(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Semantics(liveRegion: true, child: Text(text, style: bold.copyWith(fontSize: 13, color: accent))),
  );
}

/// A drawer's name, and the way out of it.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(title, style: bold.copyWith(fontSize: 20))),
      IconTap(Glyph.close, 'Close', () => Navigator.pop(context)),
    ],
  );
}

/// One part of a dialog, following the box in.
Widget dialogPart(int i, Widget child) => Reveal(index: i, time: Puff.part, step: 13, rise: 8, scale: 1, child: child);

/// The grip at the top of a drawer.
class Grip extends StatelessWidget {
  const Grip({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 38,
      height: 5,
      decoration: BoxDecoration(color: const Color(0xFF6B6B70), borderRadius: corner(4)),
    ),
  );
}

/// A drawer that floats 8 points in from the edges. With [top] it reaches
/// that far down from the top of the screen; without, it fits its content.
class Floating extends StatelessWidget {
  Floating({super.key, required this.child, this.top, Color? color, this.gradient, this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 16)}) : color = color ?? card;

  final Widget child;
  final double? top;
  final Color color;
  final Gradient? gradient;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final height = top == null ? null : (MediaQuery.sizeOf(context).height - top! - 8).clamp(200.0, double.infinity);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Material(
        color: color,
        borderRadius: corner(18),
        clipBehavior: Clip.antiAlias,
        child: Container(
          height: height,
          width: double.infinity,
          decoration: BoxDecoration(gradient: gradient),
          child: SingleChildScrollView(
            padding: padding,
            child: height == null
                ? child
                : ConstrainedBox(
                    constraints: BoxConstraints(minHeight: height - padding.vertical),
                    child: IntrinsicHeight(child: child),
                  ),
          ),
        ),
      ),
    );
  }
}

/// The "Cancel  Title" bar of the add screens.
class TopBar extends StatelessWidget {
  const TopBar(this.title, {super.key, this.back = 'Cancel', this.action});

  final String title;
  final String back;

  /// Stands opposite [back].
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Row(
      children: [
        SizedBox(
          width: 86,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Pill(
              label: back,
              // Asks first, where the screen has something to lose.
              onTap: () => Navigator.maybePop(context),
              child: SizedBox(
                width: 52,
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(back, style: bold.copyWith(fontSize: 14))),
              ),
            ),
          ),
        ),
        Expanded(
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(title, style: bold.copyWith(fontSize: 16))),
        ),
        SizedBox(width: 86, child: Align(alignment: Alignment.centerRight, child: action)),
      ],
    ),
  );
}
