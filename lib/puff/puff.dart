/// Puff, our motion system: the values and the few parts Subie needs.
/// Token names follow the Flutter port in Nimbus.
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'ease.dart';

Duration _ms(int v) => Duration(milliseconds: v);

abstract final class Puff {
  static final press = _ms(93);
  static final release = _ms(533);
  static final reveal = _ms(500);
  static final revealAt = _ms(33);
  static const revealStep = 23.3;
  static final scrimIn = _ms(133);
  static final dialogIn = _ms(240);
  static final dialogOut = _ms(160);
  static final glide = _ms(187);
  static final number = _ms(900);
  static final month = _ms(333);

  /// A mouse wheel notch.
  static final wheel = _ms(220);
  static const scroll = Cubic(.215, .61, .355, 1);

  /// The month's cards: quicker than a reveal, one close behind the other.
  static final card = _ms(260);
  static const cardStep = 11.0;

  static const rise = 26.0;
  static const scrollRise = 40.0;
  static const dialogRise = 18.0;

  static final expo = GsapEase('expo.out');
  static final soft = GsapEase('power3.out');
  static final pressDown = GsapEase('power2.out');
  static final leave = GsapEase('power2.in');
  static final recoil = GsapEase('elastic.out(1.15,0.32)');
  static const glideCurve = Cubic(.16, 1, .3, 1);

  /// The system's reduced motion setting: no visible movement.
  static bool off(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// The wider a thing is, the less it has to shrink.
  static double pressScale(double width) =>
      width > 260 ? .985 : (width > 90 ? .955 : .88);
}

final _changed = ValueNotifier(0);
var _length = const Duration(milliseconds: 300);

/// Something has just appeared under the finger: the second tap of a double tap
/// must not land on it. Call it when the screen changes without a new route.
/// A [brief] one is for a menu, whose choice may be made at once.
void holdTaps({bool brief = false}) {
  _length = Duration(milliseconds: brief ? 150 : 300);
  _changed.value++;
}

/// Takes no new touches for a moment after [holdTaps].
class TapGuard extends StatefulWidget {
  const TapGuard({super.key, required this.child});

  final Widget child;

  @override
  State<TapGuard> createState() => _TapGuardState();
}

class _TapGuardState extends State<TapGuard> with SingleTickerProviderStateMixin {
  // Its length is the same with animations turned off: it isn't one.
  late final _time = AnimationController(vsync: this, animationBehavior: AnimationBehavior.preserve);

  void _hold() {
    _time
      ..duration = _length
      ..forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    _changed.addListener(_hold);
  }

  @override
  void dispose() {
    _changed.removeListener(_hold);
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Hold(holding: () => _time.isAnimating, child: widget.child);
}

/// Like AbsorbPointer, but asked at the touch itself, so it holds before the
/// next frame has been drawn.
class _Hold extends SingleChildRenderObjectWidget {
  const _Hold({required this.holding, required super.child});

  final bool Function() holding;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHold(holding);

  @override
  void updateRenderObject(BuildContext context, _RenderHold box) => box.holding = holding;
}

class _RenderHold extends RenderProxyBox {
  _RenderHold(this.holding);

  bool Function() holding;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      holding() ? size.contains(position) : super.hitTest(result, position: position);
}

/// Goes down under a finger and springs back. Also the tap target.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.onTap,
    required this.label,
    required this.child,
    this.radius = 16,
    this.onLongPress,
    this.shadow,
  });

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String label;
  final Widget child;
  final double radius;

  /// Drawn round the control, shrinking with it. Here and not in the child,
  /// whose Material would clip it.
  final List<BoxShadow>? shadow;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, value: 1);
  var _from = 1.0;
  var _to = 1.0;
  Curve _curve = Puff.pressDown;

  double get _scale => _from + (_to - _from) * _curve.transform(_time.value);

  void _go(double to, Duration time, Curve curve) {
    _from = _scale;
    _to = to;
    _curve = curve;
    _time
      ..duration = time
      ..forward(from: 0);
  }

  void _down() {
    if (widget.onTap == null || Puff.off(context)) return;
    _go(Puff.pressScale(context.size!.width), Puff.press, Puff.pressDown);
  }

  void _up() {
    if (mounted && _to != 1) _go(1, Puff.release, Puff.recoil);
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  Widget _shaded(Widget child) => widget.shadow == null
      ? child
      : DecoratedBox(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(widget.radius), boxShadow: widget.shadow),
          child: child,
        );

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    child: AnimatedBuilder(
      animation: _time,
      builder: (_, child) =>
          Transform.scale(scale: _scale, transformHitTests: false, child: child),
      child: _shaded(Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.radius),
          onTap: widget.onTap,
          onLongPress: widget.onLongPress == null
              ? null
              : () {
                  _up();
                  widget.onLongPress!();
                },
          onTapDown: (_) => _down(),
          onTapUp: (_) => _up(),
          onTapCancel: _up,
          child: widget.child,
        ),
      )),
    ),
  );
}

/// Arrives once when first built: rises, grows and fades in.
/// [index] sets its place in the queue.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.index = 0,
    this.rise = Puff.rise,
    this.scale = .96,
    this.turn = 0,
    this.time,
    this.step = Puff.revealStep,
    this.last = 22,
    this.id,
    this.seen,
  });

  /// With [seen], what has arrived once isn't brought in again when a lazy
  /// list rebuilds it.
  final Object? id;
  final Set<Object>? seen;

  final Widget child;
  final int index;

  /// How long the arrival takes, the gap between neighbours in the queue (ms),
  /// and the last place that still waits longer than the one before.
  final Duration? time;
  final double step;
  final int last;
  final double rise;
  final double scale;

  /// Radians it swings through on the way in.
  final double turn;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final int _wait =
      Puff.revealAt.inMilliseconds +
      (widget.index.clamp(0, widget.last) * widget.step).round();
  late final _length = widget.time ?? Puff.reveal;
  late final _time = AnimationController(
    vsync: this,
    duration: _length + Duration(milliseconds: _wait),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final again =
        _time.isDismissed &&
        widget.seen != null &&
        !widget.seen!.add(widget.id!);
    if (Puff.off(context) || again) {
      _time.value = 1;
    } else if (_time.isDismissed) {
      _time.forward();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final start = _wait / (_length.inMilliseconds + _wait);
    return AnimatedBuilder(
      animation: _time,
      builder: (_, child) {
        final t = Puff.expo.transform(
          ((_time.value - start) / (1 - start)).clamp(0, 1),
        );
        return Opacity(
          opacity: t.clamp(0, 1),
          child: Transform.translate(
            offset: Offset(0, widget.rise * (1 - t)),
            child: Transform.rotate(
              angle: widget.turn * (1 - t),
              child: Transform.scale(
                scale: widget.scale + (1 - widget.scale) * t,
                child: child,
              ),
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// A drawer from the bottom: the backdrop fades, the box eases up, and both
/// leave faster than they came.
Future<T?> showPuffSheet<T>(BuildContext context, WidgetBuilder builder) {
  final off = Puff.off(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x8C000000),
    transitionDuration: off ? Duration.zero : Puff.dialogIn,
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.bottomCenter,
      // The drawer draws its own shape.
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          child: Material(type: MaterialType.transparency, child: builder(context)),
        ),
      ),
    ),
    transitionBuilder: (context, time, _, child) {
      final leaving = time.status == AnimationStatus.reverse;
      final t = leaving
          ? 1 - Puff.leave.transform(1 - time.value)
          : Puff.expo.transform(time.value);
      return Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, (leaving ? 12 : Puff.dialogRise) * (1 - t)),
          child: Transform.scale(
            scale: .96 + .04 * t,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        ),
      );
    },
  );
}

/// Text whose digits roll to their new value.
class RollingNumber extends StatelessWidget {
  const RollingNumber(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final chars = text.split('');
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < chars.length; i++)
            // Counted from the right, so units stay units as it grows.
            _Digit(chars[i], style, key: ValueKey(chars.length - i)),
        ],
      ),
    );
  }
}

class _Digit extends StatelessWidget {
  const _Digit(this.char, this.style, {super.key});

  final String char;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final digit = int.tryParse(char);
    if (digit == null) return Text(char, style: style);
    final height = MediaQuery.textScalerOf(context).scale(style.fontSize!) * 1.2;
    // Figures of one width, so a column as wide as 0 fits them all.
    final line = style.copyWith(height: 1.2, fontFeatures: const [FontFeature.tabularFigures()]);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: digit.toDouble()),
      duration: Puff.off(context) ? Duration.zero : Puff.number,
      curve: Puff.expo,
      builder: (_, v, _) {
        final low = v.floor();
        return ClipRect(
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                // Holds the width.
                Opacity(opacity: 0, child: Text('0', style: line)),
                Positioned(
                  left: 0,
                  top: -(v - low) * height,
                  child: Text('${low % 10}', style: line),
                ),
                if (v > low)
                  Positioned(
                    left: 0,
                    top: (1 - (v - low)) * height,
                    child: Text('${(low + 1) % 10}', style: line),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A dialog: the scrim fades while the box rises into place, and both leave
/// faster than they came.
Future<T?> showPuffDialog<T>(BuildContext context, WidgetBuilder builder) {
  final off = Puff.off(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0xB3000000),
    transitionDuration: off ? Duration.zero : Puff.dialogIn,
    pageBuilder: (context, _, _) => SafeArea(child: builder(context)),
    transitionBuilder: (context, time, _, child) {
      final leaving = time.status == AnimationStatus.reverse;
      final t = leaving ? 1 - Puff.leave.transform(1 - time.value) : Puff.expo.transform(time.value);
      return Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, (leaving ? 12 : Puff.dialogRise) * (1 - t)),
          child: Transform.scale(scale: .96 + .04 * t, child: child),
        ),
      );
    },
  );
}
