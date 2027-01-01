/// Puff, our motion system: the values and the few parts Subie needs.
/// Token names follow the Flutter port in Nimbus.
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show PredictiveBackEvent;

import 'ease.dart';

Duration _ms(int v) => Duration(milliseconds: v);

abstract final class Puff {
  /// 'full', 'subtle' or 'none', as chosen in Settings.
  static var level = 'full';
  /// How round corners are, against how Subie came.
  static var roundness = 1.0;
  /// Subtle is everything a further 1.8 times faster, and no ripple.
  static double get _pace => level == 'subtle' ? 1.8 : 1;
  static Duration _at(int v) => _ms((v / _pace).round());

  static Duration get press => _at(93);
  static Duration get release => _at(533);
  static Duration get reveal => _at(500);
  static Duration get revealAt => _at(33);
  static double get revealStep => 23.3 / _pace;
  static Duration get scrimIn => _at(133);
  static Duration get dialogIn => _at(240);
  static Duration get dialogOut => _at(160);
  static Duration get toastIn => _at(533);
  static Duration get toastOut => _at(300);

  /// A part of a screen opening out.
  static Duration get unfold => _at(267);

  /// A line of a menu or a dialog following its box.
  static Duration get part => _at(200);
  static Duration get glide => _at(187);
  static Duration get number => _at(900);

  /// A payment settling: the total, the tick and the week's bar.
  static Duration get quick => _at(450);
  static Duration get month => _at(333);

  /// A mouse wheel notch.
  static Duration get wheel => _at(220);
  static const scroll = Cubic(.215, .61, .355, 1);

  /// The month's cards: quicker than a reveal, one close behind the other.
  static Duration get card => _at(260);
  static double get cardStep => 11.0 / _pace;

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
      MediaQuery.disableAnimationsOf(context) || level == 'none';

  /// The wider a thing is, the less it has to shrink.
  static double pressScale(double width) =>
      width > 260 ? .985 : (width > 90 ? .955 : .88);
}

/// Every rounded corner, so that Settings can sharpen or round them all.
BorderRadius corner(num radius) => BorderRadius.circular(radius * Puff.roundness);
Radius cornerRadius(num radius) => Radius.circular(radius * Puff.roundness);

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

/// Moving between screens: the new one rises into place as a dialog does, and
/// leaves faster than it came. A swipe back drives the leaving under the finger.
class PuffPages extends PageTransitionsBuilder {
  const PuffPages();

  @override
  Duration get transitionDuration => Puff.level == 'none' ? Duration.zero : Puff.dialogIn;

  @override
  Duration get reverseTransitionDuration => Puff.level == 'none' ? Duration.zero : Puff.dialogOut;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      _Page(route: route, animation: animation, child: child);
}

class _Page extends StatefulWidget {
  const _Page({required this.route, required this.animation, required this.child});

  final PageRoute<dynamic> route;
  final Animation<double> animation;
  final Widget child;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with WidgetsBindingObserver {
  var _swiped = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Android's back gesture, shown as it is drawn.
  @override
  bool handleStartBackGesture(PredictiveBackEvent event) {
    _swiped = !event.isButtonEvent && widget.route.isCurrent && widget.route.popGestureEnabled;
    if (_swiped) widget.route.handleStartBackGesture(progress: 1 - event.progress);
    return _swiped;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent event) {
    if (_swiped) widget.route.handleUpdateBackGestureProgress(progress: 1 - event.progress);
  }

  @override
  void handleCancelBackGesture() {
    if (_swiped) widget.route.handleCancelBackGesture();
    _swiped = false;
  }

  @override
  void handleCommitBackGesture() {
    if (_swiped) widget.route.handleCommitBackGesture();
    _swiped = false;
  }

  @override
  Widget build(BuildContext context) {
    // A page that was opened before motion went off still has its time to
    // run; it is not shown for it.
    if (Puff.off(context)) {
      return AnimatedBuilder(
        animation: widget.animation,
        child: widget.child,
        builder: (_, child) => Offstage(offstage: widget.animation.status == AnimationStatus.reverse, child: child),
      );
    }
    return AnimatedBuilder(
      animation: widget.animation,
      child: widget.child,
      builder: (_, child) {
        final v = widget.animation.value;
        final leaving = widget.animation.status == AnimationStatus.reverse;
        // Under a finger the screen goes where the finger does.
        final t = widget.route.popGestureInProgress ? v : (leaving ? 1 - Puff.leave.transform(1 - v) : Puff.expo.transform(v));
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
}

/// Goes down under a finger and springs back. Also the tap target.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.onTap,
    required this.label,
    required this.child,
    this.radius = 8,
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
          decoration: BoxDecoration(borderRadius: corner(widget.radius), boxShadow: widget.shadow),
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
          // The app has its own haptics, one for each act.
          enableFeedback: false,
          borderRadius: corner(widget.radius),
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
  Reveal({
    super.key,
    required this.child,
    this.index = 0,
    this.rise = Puff.rise,
    this.scale = .96,
    this.turn = 0,
    this.time,
    this.step,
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
  final double? step;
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
      (widget.index.clamp(0, widget.last) * (widget.step ?? Puff.revealStep)).round();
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
  // A page route, not a dialog: only between pages can a logo fly.
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<T>(
    opaque: false,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x8C000000),
    transitionDuration: off ? Duration.zero : Puff.dialogIn,
    reverseTransitionDuration: off ? Duration.zero : Puff.dialogIn,
    pageBuilder: (context, _, _) => Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      // Keeps to one side of a foldable's hinge.
      child: DisplayFeatureSubScreen(child: Align(
        alignment: Alignment.bottomCenter,
        // The drawer draws its own shape.
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SafeArea(
            child: Material(type: MaterialType.transparency, child: builder(context)),
          ),
        ),
      )),
    ),
    transitionsBuilder: (context, time, _, child) {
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
  ));
}

/// Text whose digits roll to their new value.
class RollingNumber extends StatelessWidget {
  const RollingNumber(this.text, {super.key, required this.style, this.time});

  final Duration? time;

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
            _Digit(chars[i], style, time, key: ValueKey(chars.length - i)),
        ],
      ),
    );
  }
}

class _Digit extends StatelessWidget {
  const _Digit(this.char, this.style, this.time, {super.key});

  final Duration? time;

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
      duration: Puff.off(context) ? Duration.zero : time ?? Puff.number,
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
