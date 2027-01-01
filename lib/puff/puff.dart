/// Subie's side of Puff, our motion system: the package does the moving, and
/// this keeps the settings, and the parts only Subie has.
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show PredictiveBackEvent;
import 'package:puff/puff.dart';

export 'package:puff/puff.dart';

abstract final class Puff {
  /// 'full', 'subtle' or 'none', as chosen in Settings.
  static var level = 'full';
  /// How round corners are, against how Subie came.
  static var roundness = 1.0;

  /// The same, as the package takes it.
  static PuffMotionPrefs get prefs => PuffMotionPrefs(intensity: PuffMotionIntensity.parse(level));

  /// A length as Puff gives them, in its own seconds.
  static Duration time(double seconds) =>
      PuffMotionData(prefs: PuffMotionPrefs(intensity: level == 'subtle' ? PuffMotionIntensity.subtle : PuffMotionIntensity.full)).gsap(seconds);

  static Duration get reveal => time(puffRevealDuration);

  /// A part of a screen opening out.
  static Duration get unfold => time(PuffDisclosure.openSeconds);
  static Duration get glide => time(PuffDurations.interactive.inMilliseconds / 1000);

  /// A payment settling: the tick and the week's bar.
  static Duration get quick => time(.675);

  /// A screen coming, and going.
  static Duration get pageIn => time(_panel.enter!.duration);
  static Duration get pageOut => time(_panel.exit!.duration);

  /// The intro's pages turning.
  static Duration get month => time(.5);

  /// The month's cards: Subie's own, quicker than a reveal, one close behind
  /// the other. In Puff's seconds.
  static const card = .39;
  static const cardStep = .0165;

  static final expo = PuffEase.out;
  static final soft = PuffEase.soft;
  static const glideCurve = PuffCurves.outExpo;

  static final _panel = PuffPresenceSpecs.modalPanel;

  /// The system's reduced motion setting: no visible movement.
  static bool off(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) || level == 'none';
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
  Duration get transitionDuration => Puff.level == 'none' ? Duration.zero : Puff.pageIn;

  @override
  Duration get reverseTransitionDuration => Puff.level == 'none' ? Duration.zero : Puff.pageOut;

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
        final enter = Puff._panel.enter!;
        final exit = Puff._panel.exit!;
        final gone = leaving ? exit.to.applyTo(PuffPose.identity) : enter.from;
        // Under a finger the screen goes where the finger does.
        final t = widget.route.popGestureInProgress ? v : (leaving ? 1 - exit.ease.transform(1 - v) : enter.ease.transform(v));
        return PuffPoseView(pose: PuffPose.lerp(gone, PuffPose.identity, t), child: child!);
      },
    );
  }
}

/// Goes down under a finger and springs back. Also the tap target.
class Press extends StatelessWidget {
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

  Widget _shaded(Widget child) => shadow == null
      ? child
      : DecoratedBox(
          decoration: BoxDecoration(borderRadius: corner(radius), boxShadow: shadow),
          child: child,
        );

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: PuffPressMotion(
      enabled: onTap != null,
      borderRadius: corner(radius),
      child: _shaded(Material(
        type: MaterialType.transparency,
        child: InkWell(
          // The app has its own haptics, one for each act.
          enableFeedback: false,
          borderRadius: corner(radius),
          onTap: onTap,
          onLongPress: onLongPress,
          child: child,
        ),
      )),
    ),
  );
}

/// Arrives once when first built, as Puff's items do: rises, grows and comes
/// into focus. [index] sets its place in the queue.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.index = 0,
    this.tile = false,
    this.scrolled = false,
    this.rise,
    this.scale,
    this.time,
    this.step,
    this.id,
    this.seen,
  });

  /// With [seen], what has arrived once isn't brought in again when a lazy
  /// list rebuilds it.
  final Object? id;
  final Set<Object>? seen;

  final Widget child;
  final int index;

  /// A small square thing: it turns and springs up.
  final bool tile;

  /// Come upon by scrolling, and not there as the screen opened.
  final bool scrolled;

  /// Where it sets off from, and how long it takes, when not as Puff has it.
  /// The times are in Puff's seconds.
  final double? rise;
  final double? scale;
  final double? time;
  final double? step;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> {
  late final bool _again = widget.seen != null && !widget.seen!.add(widget.id!);

  @override
  Widget build(BuildContext context) {
    final Reveal(:index, :step, :rise, :scale, :child) = widget;
    final spec = puffRevealSpec(
      kind: widget.tile ? PuffRevealKind.tile : PuffRevealKind.standard,
      fromScroll: widget.scrolled,
      // Something given its own way in only grows or rises.
      blur: rise == null && scale == null && index < puffRevealBlurLimit,
    );
    return PuffFrom(
      play: !_again,
      from: _again ? PuffPose.identity : spec.from.copyWith(y: rise, scale: scale),
      duration: widget.time ?? spec.duration,
      delay: step != null
          ? puffRevealViewDelay + index * step
          : widget.scrolled
          ? puffScrollRevealDelay(index)
          : puffRevealDelay(index, base: puffRevealViewDelay),
      ease: spec.ease,
      child: child,
    );
  }
}

/// [child] coming with the route round it and going as that is closed.
Widget puffRoute(Animation<double> time, PuffPresenceSpec spec, {AlignmentGeometry origin = Alignment.center, required Widget child}) => AnimatedBuilder(
  animation: time,
  builder: (_, child) => PuffPresence(visible: time.isForwardOrCompleted, spec: spec, origin: origin, child: child!),
  child: child,
);

/// The box of a dialog or a drawer, and the parts that follow it in.
final _box = PuffPresenceSpec(layer: PuffPresenceSpecs.modalPanel, cascade: PuffPresenceSpecs.modalParts);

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
    transitionDuration: off ? Duration.zero : Puff.pageIn,
    reverseTransitionDuration: off ? Duration.zero : Puff.pageOut,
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
    transitionsBuilder: (context, time, _, child) => puffRoute(time, _box, origin: Alignment.bottomCenter, child: child),
  ));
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
      duration: Puff.off(context) ? Duration.zero : PuffNumberFlowTiming.transform,
      curve: PuffNumberFlowTiming.transformEase,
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
    transitionDuration: off ? Duration.zero : Puff.pageIn,
    pageBuilder: (context, _, _) => SafeArea(child: builder(context)),
    transitionBuilder: (context, time, _, child) => puffRoute(time, _box, child: child),
  );
}
