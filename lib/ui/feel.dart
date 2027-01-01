/// What the app feels like in the hand: one set of haptics, the logo that
/// travels with you, and the tick that draws itself.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../puff/puff.dart';

/// Three touches and no others: picking, paying, and taking away.
abstract final class Buzz {
  /// Off when Settings says so.
  static var on = true;
  static void pick() => on ? HapticFeedback.selectionClick() : null;
  static void done() => on ? HapticFeedback.mediumImpact() : null;
  static void gone() => on ? HapticFeedback.heavyImpact() : null;
}

/// The one logo that leaves its place when a drawer opens. Only one at a time,
/// so a service shown twice on a screen is never claimed by both.
final _from = ValueNotifier<(String, Object)?>(null);

/// [id]'s logo at [place] is the one about to travel.
void takeFlight(String id, Object place) => _from.value = (id, place);

/// A logo that can travel from here.
class Flies extends StatelessWidget {
  const Flies({super.key, required this.id, required this.place, required this.child});

  final String id;
  final Object place;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _from,
    child: child,
    builder: (_, from, child) => from != null && from.$1 == id && identical(from.$2, place) ? Landing(id: id, child: child!) : child!,
  );
}

/// Where a travelling logo arrives, and leaves from on the way back.
class Landing extends StatelessWidget {
  const Landing({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) => Hero(
    tag: 'logo $id',
    // The icons have a size of their own, so they are scaled on the way.
    // In flight it is above every page, and would lose their text style: a
    // letter tile would be drawn with Flutter's yellow underline.
    flightShuttleBuilder: (_, _, _, _, to) => DefaultTextStyle(style: DefaultTextStyle.of(to).style, child: FittedBox(child: (to.widget as Hero).child)),
    child: child,
  );
}

/// A tick that draws itself. [play] false shows it already drawn.
class DrawnTick extends StatelessWidget {
  const DrawnTick({super.key, required this.size, required this.color, this.play = true});

  final double size;
  final Color color;
  final bool play;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: play && !Puff.off(context) ? 0 : 1, end: 1),
    duration: Puff.quick,
    curve: Puff.glideCurve,
    builder: (_, t, _) => CustomPaint(size: Size.square(size), painter: _Tick(t, color)),
  );
}

class _Tick extends CustomPainter {
  _Tick(this.drawn, this.color);

  final double drawn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * .16, size.height * .54)
      ..lineTo(size.width * .40, size.height * .76)
      ..lineTo(size.width * .84, size.height * .28);
    final all = path.computeMetrics().first;
    canvas.drawPath(
      all.extractPath(0, all.length * drawn),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * .18
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Tick old) => old.drawn != drawn || old.color != color;
}

/// The calendar's paid mark. It springs and draws when a day is paid while you
/// watch, and is simply there on a day paid before.
class DoneBadge extends StatefulWidget {
  const DoneBadge({super.key, required this.done, required this.color, required this.ink});

  final bool done;
  final Color color;
  final Color ink;

  @override
  State<DoneBadge> createState() => _DoneBadgeState();
}

class _DoneBadgeState extends State<DoneBadge> {
  var _fresh = false;

  @override
  void didUpdateWidget(DoneBadge old) {
    super.didUpdateWidget(old);
    if (widget.done != old.done) _fresh = widget.done;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.done) return const SizedBox.shrink();
    final mark = Container(
      width: 16,
      height: 16,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: widget.color, borderRadius: corner(5)),
      child: DrawnTick(size: 11, color: widget.ink, play: _fresh),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: _fresh && !Puff.off(context) ? .6 : 1, end: 1),
      duration: Puff.quick,
      curve: const Cubic(.34, 1.56, .64, 1),
      builder: (_, t, child) => Transform.scale(scale: t, child: child),
      child: mark,
    );
  }
}
