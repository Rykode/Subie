/// Swipe a row to the left for what can be done with it. It follows the
/// finger, then settles open or shut; one row is open at a time.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart';

import '../puff/puff.dart';
import 'glyph.dart';
import 'theme.dart';

typedef SwipeAction = ({String label, String glyph, Color color, Color textColor, VoidCallback onTap});

/// The row that is open, if any.
final _open = ValueNotifier<Object?>(null);

class SwipeRow extends StatefulWidget {
  const SwipeRow({super.key, required this.actions, required this.child, this.gap = 8});

  final List<SwipeAction> actions;
  final Widget child;

  /// The space the child leaves under itself, which the actions leave too.
  final double gap;

  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow> with SingleTickerProviderStateMixin {
  static const _each = 80.0;

  /// How far open, 0 to 1.
  late final _shown = AnimationController(vsync: this);
  final _me = Object();

  double get _width => _each * widget.actions.length;

  /// Kept, because a row can be torn down under a resting finger, when it is
  /// too late to ask.
  var _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = Puff.off(context);
  }

  @override
  void initState() {
    super.initState();
    _open.addListener(_another);
  }

  @override
  void dispose() {
    _open.removeListener(_another);
    _shown.dispose();
    super.dispose();
  }

  void _another() {
    if (_open.value != _me && _shown.value > 0) _settle(false);
  }

  void _settle(bool open) {
    if (!mounted) return;
    if (open) {
      _open.value = _me;
    } else if (_open.value == _me) {
      _open.value = null;
    }
    final to = open ? 1.0 : 0.0;
    _still ? _shown.value = to : _shown.animateTo(to, duration: Puff.glide, curve: Puff.glideCurve);
  }

  void _run(SwipeAction a) {
    // The row slides back under the finger.
    holdTaps();
    HapticFeedback.lightImpact();
    _settle(false);
    a.onTap();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    // A screen reader has no swipe to spare: the same, as actions.
    customSemanticsActions: {for (final a in widget.actions) CustomSemanticsAction(label: a.label): () => _run(a)},
    // A touch on another row shuts the open one.
    child: Listener(
      onPointerDown: (_) {
        if (_open.value != _me) _open.value = null;
      },
      child: GestureDetector(
      onHorizontalDragStart: (_) {
        _shown.stop();
        _open.value = _me;
      },
      onHorizontalDragUpdate: (d) => _shown.value -= d.delta.dx / _width,
      onHorizontalDragEnd: (d) {
        final speed = d.velocity.pixelsPerSecond.dx;
        _settle(speed < -300 || (speed <= 300 && _shown.value > .5));
      },
      onHorizontalDragCancel: () => _settle(_shown.value > .5),
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _shown,
          child: widget.child,
          builder: (context, child) {
            final by = _shown.value * _width;
            return Stack(
              children: [
                Transform.translate(offset: Offset(-by, 0), child: child),
                if (by > 0) ...[
                  // While open, a tap on the row only shuts it.
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    right: by,
                    child: GestureDetector(behavior: HitTestBehavior.opaque, excludeFromSemantics: true, onTap: () => _settle(false)),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: widget.gap,
                    width: by,
                    child: Row(
                      children: [
                        for (final a in widget.actions)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: Press(
                                onTap: () => _run(a),
                                label: a.label,
                                radius: 10,
                                child: Ink(
                                  height: double.infinity,
                                  decoration: BoxDecoration(color: a.color, borderRadius: BorderRadius.circular(10)),
                                  child: Center(
                                    child: ExcludeSemantics(
                                      child: Padding(
                                        padding: const EdgeInsets.all(4),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Glyph(a.glyph, size: 18, color: a.textColor),
                                              const SizedBox(height: 2),
                                              Text(a.label, style: bold.copyWith(fontSize: 12, color: a.textColor)),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    ),
    ),
  );
}

/// Pull sideways to turn to the next or the one before. The child follows the
/// finger, and goes back if it isn't pulled far or fast enough.
class TurnSwipe extends StatefulWidget {
  const TurnSwipe({super.key, required this.onTurn, required this.child});

  /// 1 for the next, -1 for the one before.
  final ValueChanged<int> onTurn;
  final Widget child;

  @override
  State<TurnSwipe> createState() => _TurnSwipeState();
}

class _TurnSwipeState extends State<TurnSwipe> with SingleTickerProviderStateMixin {
  static const _far = 72.0;
  static const _fast = 200.0;

  /// How far the finger has gone, sideways.
  late final _pull = AnimationController.unbounded(vsync: this);

  @override
  void dispose() {
    _pull.dispose();
    super.dispose();
  }

  void _back() => Puff.off(context) ? _pull.value = 0 : _pull.animateTo(0, duration: Puff.glide, curve: Puff.glideCurve);

  void _end(DragEndDetails d) {
    final speed = d.primaryVelocity ?? 0;
    final at = _pull.value;
    // A flick the other way from the pull calls it off.
    final by = speed.abs() > _fast
        ? (at * speed < 0 ? 0 : (speed < 0 ? 1 : -1))
        : (at.abs() > _far ? (at < 0 ? 1 : -1) : 0);
    if (by == 0) return _back();
    widget.onTurn(by);
    // Eased back, not snapped: what stays in place would jump. It takes as
    // long as the new one does to come in, so the two move as one.
    if (Puff.off(context)) {
      _pull.value = 0;
    } else {
      _pull.animateTo(0, duration: Puff.reveal, curve: Puff.soft);
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onHorizontalDragStart: (_) => _pull.stop(),
    onHorizontalDragUpdate: (d) => _pull.value += d.delta.dx,
    onHorizontalDragEnd: _end,
    onHorizontalDragCancel: _back,
    child: AnimatedBuilder(
      animation: _pull,
      child: widget.child,
      builder: (context, child) => Transform.translate(
        // Half the finger's way, so it feels held.
        offset: Offset(_pull.value / 2, 0),
        child: Opacity(opacity: (1 - _pull.value.abs() / 600).clamp(.4, 1), child: child),
      ),
    ),
  );
}
