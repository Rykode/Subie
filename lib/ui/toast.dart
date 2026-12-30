/// Short messages with an Undo, over every screen. Each flies in from the
/// side, and on leaving closes its own gap.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../puff/ease.dart';
import '../puff/puff.dart';
import 'parts.dart';
import 'theme.dart';

typedef _Note = ({Key key, String text, VoidCallback onUndo});

final _notes = ValueNotifier<List<_Note>>(const []);

/// Whether another screen, drawer or menu is open over the home screen. The
/// messages wait until it closes, so they are never in its way.
final _covered = ValueNotifier(false);

class _Watch extends NavigatorObserver {
  // After the frame: routes change while widgets are being built.
  void _look() {
    // At once, not after the frame: the second tap may come before it.
    holdTaps();
    WidgetsBinding.instance.addPostFrameCallback((_) => _covered.value = navigator?.canPop() ?? false);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _look();
    // A menu dims nothing, and is meant to be chosen from straight away.
    if (route is PopupRoute && route.barrierColor == null) holdTaps(brief: true);
  }
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _look();
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _look();
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _look();
}

final NavigatorObserver toastWatch = _Watch();

/// For when what could be undone has been overtaken, as by a restore.
void clearUndo() => _notes.value = const [];

/// At most four; the oldest goes first.
void showUndo(String text, VoidCallback onUndo) {
  final next = [..._notes.value, (key: UniqueKey(), text: text, onUndo: onUndo)];
  _notes.value = next.length > 4 ? next.sublist(next.length - 4) : next;
}

/// Sits above the navigator, so a message outlasts the screen that sent it.
class ToastHost extends StatelessWidget {
  const ToastHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Stack(
      children: [
        child,
        Positioned(
          left: 16,
          right: 16,
          // Clear of the wide button at the bottom, and of the keyboard.
          bottom: media.viewInsets.bottom + media.padding.bottom + 92,
          child: ListenableBuilder(
            listenable: Listenable.merge([_notes, _covered]),
            builder: (context, _) => Offstage(
              offstage: _covered.value,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [for (final n in _notes.value) _Toast(n, covered: _covered.value, key: n.key)],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Toast extends StatefulWidget {
  const _Toast(this.note, {required this.covered, super.key});

  final _Note note;
  final bool covered;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  static final _toss = GsapEase('back.out(1.5)');
  static final _dive = GsapEase('power3.in');

  late final _time = AnimationController(vsync: this, duration: const Duration(milliseconds: 533), reverseDuration: const Duration(milliseconds: 300));
  Timer? _life;
  var _going = false;
  var _undone = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_time.isDismissed) return;
    _count();
    Puff.off(context) ? _time.value = 1 : _time.forward();
  }

  /// The time only runs while it can be seen.
  void _count() {
    _life?.cancel();
    if (widget.covered || _going) return;
    // Longer for a screen reader, which takes a while to get there.
    _life = Timer(Duration(seconds: MediaQuery.accessibleNavigationOf(context) ? 20 : 6), _leave);
  }

  @override
  void didUpdateWidget(_Toast old) {
    super.didUpdateWidget(old);
    if (old.covered != widget.covered) _count();
  }

  Future<void> _leave() async {
    if (_going || !mounted) return;
    _going = true;
    _life?.cancel();
    if (!Puff.off(context)) await _time.reverse().orCancel.catchError((_) {});
    _notes.value = [for (final n in _notes.value) if (n.key != widget.note.key) n];
  }

  @override
  void dispose() {
    _life?.cancel();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _time,
    builder: (_, child) {
      final out = _time.status == AnimationStatus.reverse;
      final t = out ? 1 - _dive.transform(1 - _time.value) : _toss.transform(_time.value);
      final from = out ? .9 : .8;
      return Align(
        alignment: Alignment.topCenter,
        heightFactor: out ? t.clamp(0, 1) : 1,
        child: Opacity(
          opacity: t.clamp(0, 1),
          child: Transform.translate(
            offset: Offset((out ? 80 : 110) * (1 - t), 0),
            child: Transform.rotate(
              angle: out ? 0 : .14 * (1 - t),
              child: Transform.scale(scale: from + (1 - from) * t, child: child),
            ),
          ),
        ),
      );
    },
    child: Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        // Its own node, or a screen reader takes the whole screen for it.
        container: true,
        liveRegion: true,
        child: Material(
          color: raised,
          elevation: 8,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Expanded(child: Text(widget.note.text, style: bold.copyWith(fontSize: 14), maxLines: 2, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                Pill(
                  label: 'Undo',
                  color: const Color(0x1FFFFFFF),
                  onTap: () {
                    // Not the second tap of whatever brought it up; still
                    // good while it is on its way out.
                    if (_undone || (!_going && _time.isAnimating && _time.value < .75)) return;
                    _undone = true;
                    widget.note.onUndo();
                    _leave();
                  },
                  child: Text('Undo', style: bold.copyWith(fontSize: 14, color: accent)),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
