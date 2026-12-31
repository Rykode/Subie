/// Subie's own dialogs, switch, menus, pickers and field controls, in place of
/// the ones Flutter comes with.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/subscription.dart';
import '../puff/puff.dart';
import 'glyph.dart';
import 'parts.dart';
import 'theme.dart';

const _box = Color(0xFF1F2229);

/// What a dialog's button is for, which gives it its colour.
enum Kind { main, plain, danger }

typedef DialogAction = (String label, VoidCallback onTap, Kind kind);

/// A box in the drawers' colour with its buttons along the bottom. Two sit side
/// by side; more, or large text, stack with the main one on top.
class PuffDialog extends StatelessWidget {
  const PuffDialog({super.key, required this.title, this.head, this.content, required this.actions});

  /// Read out as the dialog's name, and shown unless there is a [head].
  final String title;
  final Widget? head;
  final Widget? content;

  /// The way out first, the main choice last.
  final List<DialogAction> actions;

  Widget _button(DialogAction a) => BigButton(
    a.$1,
    onTap: a.$2,
    height: 48,
    radius: 8,
    fontSize: 14,
    color: switch (a.$3) { Kind.main => accent, Kind.danger => danger, Kind.plain => raised },
    textColor: switch (a.$3) {
      Kind.main => onAccent,
      Kind.plain => ink,
      Kind.danger => bg,
    },
  );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final row = actions.length == 2 && media.textScaler.scale(14) <= 18;
    return AnimatedPadding(
      // Clear of the keyboard.
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + media.viewInsets.bottom),
      duration: Puff.off(context) ? Duration.zero : Puff.glide,
      curve: Puff.glideCurve,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: title,
            child: Material(
              color: _box,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    dialogPart(
                      0,
                      head ?? Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 0), child: Text(title, style: bold.copyWith(fontSize: 20, color: ink))),
                    ),
                    if (content != null) ...[
                      const SizedBox(height: 12),
                      dialogPart(1, DefaultTextStyle.merge(style: dim.copyWith(fontSize: 14, height: 1.4), child: content!)),
                    ],
                    const SizedBox(height: 16),
                    dialogPart(
                      2,
                      row
                          ? Row(children: [Expanded(child: _button(actions.first)), const SizedBox(width: 8), Expanded(child: _button(actions.last))])
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final (i, a) in actions.reversed.indexed) ...[if (i > 0) const SizedBox(height: 8), _button(a)],
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Words that can be tapped, where a button would be too much.
class TextTap extends StatelessWidget {
  const TextTap(this.text, {super.key, required this.onTap, this.color = accent, this.padding = 12});

  final String text;
  final VoidCallback onTap;
  final Color color;
  final double padding;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: text,
    radius: 8,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 44),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: padding),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: ExcludeSemantics(child: Text(text, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 14, color: color))),
        ),
      ),
    ),
  );
}

/// An on/off switch. The thumb stretches under the finger and glides across.
class Toggle extends StatefulWidget {
  const Toggle({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<Toggle> createState() => _ToggleState();
}

class _ToggleState extends State<Toggle> {
  var _down = false;
  var _focused = false;
  var _dragged = 0.0;

  void _set(bool on) {
    if (on == widget.value) return;
    HapticFeedback.selectionClick();
    widget.onChanged(on);
  }

  void _hold(bool down) {
    if (mounted) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final off = Puff.off(context);
    final time = off ? Duration.zero : Puff.glide;
    return Semantics(
      toggled: widget.value,
      enabled: true,
      onTap: () => _set(!widget.value),
      child: FocusableActionDetector(
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _set(!widget.value))},
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapDown: (_) => _hold(true),
        onTapUp: (_) => _hold(false),
        onTapCancel: () => _hold(false),
        onTap: () => _set(!widget.value),
        onHorizontalDragStart: (_) => _dragged = 0,
        onHorizontalDragUpdate: (d) => _dragged += d.delta.dx,
        onHorizontalDragCancel: () => _hold(false),
        // A flick goes by its direction, a slow drag by how far it went.
        onHorizontalDragEnd: (d) {
          _hold(false);
          final v = d.primaryVelocity ?? 0;
          final way = v != 0 ? v : _dragged;
          if (way != 0) _set(way > 0);
        },
        child: SizedBox(
          width: 52,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: time,
              curve: Puff.glideCurve,
              width: 52,
              height: 32,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: widget.value ? accent : raised, borderRadius: BorderRadius.circular(8)),
              foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: _focused ? Border.all(color: ink, width: 2) : null),
              child: AnimatedAlign(
                duration: time,
                curve: Puff.glideCurve,
                alignment: widget.value ? Alignment.centerRight : Alignment.centerLeft,
                child: AnimatedContainer(
                  duration: time,
                  curve: Puff.glideCurve,
                  width: _down && !off ? 28 : 24,
                  height: 24,
                  decoration: BoxDecoration(color: widget.value ? onAccent : soft, borderRadius: BorderRadius.circular(4)),
                ),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// A menu that opens from the thing that was tapped. [current] is ticked, and
/// [special] is said in the accent, as "+ New" is.
Future<T?> pickFrom<T>(BuildContext context, Map<T, String> options, {T? current, T? special}) {
  final navigator = Navigator.of(context);
  final box = context.findRenderObject()! as RenderBox;
  final area = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final at = box.localToGlobal(Offset.zero, ancestor: area) & box.size;
  final media = MediaQuery.of(context);
  final below = area.size.height - media.padding.bottom - media.viewInsets.bottom - at.bottom - 16;
  final above = at.top - media.padding.top - 16;
  final wanted = options.length * 48.0 + 16;
  final up = wanted > below && above > below;
  final room = (up ? above : below).clamp(160.0, double.infinity);
  final chosen = navigator.push(_Menu<T>(options: options, current: current, special: special, at: at, up: up, room: room, off: Puff.off(context), screen: media.size));
  // No room on either side: it covers its own button, under a finger still
  // tapping. After the push, whose own shorter hold would cut this one.
  if (wanted > below && wanted > above) holdTaps();
  return chosen;
}

class _Menu<T> extends PopupRoute<T> {
  _Menu({required this.options, required this.current, required this.special, required this.at, required this.up, required this.room, required this.off, required this.screen});

  final Map<T, String> options;
  final T? current;
  final T? special;
  final Rect at;
  final bool up;
  final double room;
  final bool off;
  final Size screen;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => 'Close';
  @override
  Duration get transitionDuration => off ? Duration.zero : Puff.dialogIn;
  @override
  Duration get reverseTransitionDuration => off ? Duration.zero : Puff.dialogOut;

  @override
  Widget buildPage(BuildContext context, Animation<double> time, Animation<double> other) {
    // Turned or resized, its button is somewhere else now.
    if (MediaQuery.sizeOf(context) != screen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isActive) navigator?.removeRoute(this);
      });
    }
    final rows = options.entries.toList();
    return CustomSingleChildLayout(
      delegate: _Under(at, up),
      child: AnimatedBuilder(
        animation: time,
        builder: (_, child) {
          final leaving = time.status == AnimationStatus.reverse;
          final t = leaving ? 1 - Puff.leave.transform(1 - time.value) : Puff.expo.transform(time.value);
          final left = at.center.dx < MediaQuery.sizeOf(context).width / 2;
          return Opacity(
            opacity: t.clamp(0, 1),
            child: Transform.scale(
              scale: .9 + .1 * t,
              alignment: Alignment(left ? -1 : 1, up ? 1 : -1),
              child: child,
            ),
          );
        },
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: 'Menu',
          child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: room, minWidth: 184, maxWidth: MediaQuery.sizeOf(context).width - 16),
          child: Material(
            color: raised,
            elevation: 12,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: IntrinsicWidth(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, o) in rows.indexed)
                      Reveal(
                        index: i,
                        last: 12,
                        time: const Duration(milliseconds: 200),
                        step: 13,
                        rise: 8,
                        scale: 1,
                        child: _InView(
                          when: o.key == current,
                          child: Semantics(
                          selected: o.key == current,
                          child: Press(
                            onTap: () => Navigator.pop<T>(context, o.key),
                            label: o.value,
                            radius: 8,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Ink(
                                decoration: BoxDecoration(color: o.key == current ? const Color(0x264C7DFF) : Colors.transparent, borderRadius: BorderRadius.circular(8)),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: ExcludeSemantics(
                                  child: Row(
                                    children: [
                                      Expanded(child: Text(o.value, style: bold.copyWith(fontSize: 14, color: o.key == special ? accent : ink))),
                                      const SizedBox(width: 12),
                                      SizedBox(width: 16, child: o.key == current ? const Glyph(Glyph.check, size: 16, color: accent) : null),
                                    ],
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
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Scrolls itself into sight as it appears, so a long menu opens at its choice.
class _InView extends StatefulWidget {
  const _InView({required this.when, required this.child});

  final bool when;
  final Widget child;

  @override
  State<_InView> createState() => _InViewState();
}

class _InViewState extends State<_InView> {
  @override
  void initState() {
    super.initState();
    if (!widget.when) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: .5);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Lines a menu up with its button: under it, or over it when [up].
class _Under extends SingleChildLayoutDelegate {
  _Under(this.at, this.up);

  final Rect at;
  final bool up;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => box.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final x = at.center.dx < size.width / 2 ? at.left : at.right - child.width;
    final y = up ? at.top - 4 - child.height : at.bottom + 4;
    return Offset(x.clamp(8, (size.width - child.width - 8).clamp(8, size.width)), y.clamp(8, (size.height - child.height - 8).clamp(8, size.height)));
  }

  @override
  bool shouldRelayout(_Under old) => old.at != at || old.up != up;
}

/// A value that opens a menu of the others.
class MenuValue<T> extends StatelessWidget {
  const MenuValue({super.key, required this.value, required this.options, required this.onPick, this.special});

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onPick;
  final T? special;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (anchor) => Press(
      onTap: () async {
        final v = await pickFrom<T>(anchor, options, current: value, special: special);
        if (v != null && anchor.mounted) onPick(v);
      },
      label: options[value] ?? '$value',
      radius: 8,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(options[value] ?? '$value', style: bold.copyWith(fontSize: 14, color: ink)),
              const SizedBox(width: 8),
              const Glyph(Glyph.down, size: 14),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A filled, rounded field. The label rises inside the box, not across its edge.
InputDecoration field({String? hint, String? label, String? error, String? prefix, String? suffix, Widget? icon}) {
  OutlineInputBorder ring(Color color) => OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: color, width: 2));
  final box = UnderlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none);
  return InputDecoration(
    hintText: hint,
    labelText: label,
    labelStyle: const TextStyle(color: soft, fontSize: 14, fontWeight: FontWeight.w500),
    errorText: error,
    errorMaxLines: 3,
    errorStyle: const TextStyle(color: danger, fontSize: 13, fontWeight: FontWeight.w500),
    hintStyle: const TextStyle(color: soft, fontSize: 14, fontWeight: FontWeight.w500),
    prefixText: prefix,
    suffixText: suffix,
    prefixIcon: icon,
    prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    filled: true,
    fillColor: raised,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: box,
    // A label sits in the fill, so only an unlabelled field is ringed.
    focusedBorder: label == null ? ring(accent) : box,
    errorBorder: label == null ? ring(danger) : box,
    focusedErrorBorder: label == null ? ring(danger) : box,
  );
}

/// The cut, copy and paste bar over selected text.
Widget fieldMenu(BuildContext context, EditableTextState state) {
  final items = state.contextMenuButtonItems;
  if (items.isEmpty) return const SizedBox.shrink();
  final at = state.contextMenuAnchors;
  return TextSelectionToolbar(
    anchorAbove: at.primaryAnchor,
    anchorBelow: at.secondaryAnchor ?? at.primaryAnchor,
    toolbarBuilder: (context, child) => Material(color: raised, elevation: 8, borderRadius: BorderRadius.circular(8), clipBehavior: Clip.antiAlias, child: child),
    children: [
      for (final item in items)
        Semantics(
          button: true,
          child: InkWell(
          onTap: item.onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(AdaptiveTextSelectionToolbar.getButtonLabel(context, item), style: bold.copyWith(fontSize: 14, color: ink)),
              ),
            ),
          ),
          ),
        ),
    ],
  );
}

/// One day, from a month laid out as the home screen lays it.
class DateDialog extends StatefulWidget {
  const DateDialog({super.key, required this.initial, required this.today, required this.month});

  final DateTime initial;
  final DateTime today;

  /// Asks for a month to jump to, from the one shown.
  final Future<DateTime?> Function(BuildContext, DateTime) month;

  @override
  State<DateDialog> createState() => _DateDialogState();
}

class _DateDialogState extends State<DateDialog> {
  static final _first = DateTime(2000), _last = DateTime(2100, 12);
  late var _shown = DateTime(widget.initial.year, widget.initial.month);

  void _show(DateTime m) {
    if (m.isBefore(_first) || m.isAfter(_last)) return;
    setState(() => _shown = DateTime(m.year, m.month));
  }

  Widget _day(int? d) {
    if (d == null) return const Expanded(child: SizedBox(height: 44));
    final date = DateTime(_shown.year, _shown.month, d);
    final on = date == widget.initial;
    final today = date == widget.today;
    return Expanded(
      child: Semantics(
        selected: on,
        child: Press(
          onTap: () => Navigator.pop(context, date),
          label: '$d ${months[date.month - 1]} ${date.year}${today ? ', today' : ''}',
          radius: 8,
          child: Container(
            height: 40,
            margin: const EdgeInsets.all(2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? accent : cell,
              borderRadius: BorderRadius.circular(8),
              border: today && !on ? Border.all(color: ink, width: 2) : null,
            ),
            child: ExcludeSemantics(
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('$d', style: bold.copyWith(fontSize: 14, color: on ? onAccent : ink))),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final blanks = _shown.weekday - 1;
    final count = DateTime(_shown.year, _shown.month + 1, 0).day;
    // Six weeks always, so the box doesn't jump from month to month.
    final cells = [for (var i = 0; i < 42; i++) i < blanks || i >= blanks + count ? null : i - blanks + 1];
    final name = '${months[_shown.month - 1]} ${_shown.year}';
    return PuffDialog(
      title: 'Choose a date',
      head: Row(
        children: [
          IconTap(Glyph.left, 'Previous month', _shown.isAfter(_first) ? () => _show(DateTime(_shown.year, _shown.month - 1)) : null, size: 18),
          Expanded(
            child: Press(
              onTap: () async {
                final m = await widget.month(context, _shown);
                if (m != null && mounted) _show(m);
              },
              label: '$name, choose a month',
              radius: 8,
              child: SizedBox(
                height: 44,
                child: Center(child: ExcludeSemantics(child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: bold.copyWith(fontSize: 16, color: ink))))),
              ),
            ),
          ),
          IconTap(Glyph.right, 'Next month', _shown.isBefore(_last) ? () => _show(DateTime(_shown.year, _shown.month + 1)) : null, size: 18),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S']) Expanded(child: Text(d, textAlign: TextAlign.center, style: dim)),
            ],
          ),
          const SizedBox(height: 4),
          for (var w = 0; w < 6; w++) Row(children: [for (var i = 0; i < 7; i++) _day(cells[w * 7 + i])]),
        ],
      ),
      actions: [
        ('Cancel', () => Navigator.pop(context), Kind.plain),
        ('Today', () => Navigator.pop(context, widget.today), Kind.plain),
      ],
    );
  }
}

/// A time of day, on two wheels. Pops the minute of the day.
class TimeDialog extends StatefulWidget {
  const TimeDialog({super.key, required this.minute});

  final int minute;

  @override
  State<TimeDialog> createState() => _TimeDialogState();
}

class _TimeDialogState extends State<TimeDialog> {
  late var _hour = widget.minute ~/ 60;
  late var _minute = widget.minute % 60;

  Widget _half(bool pm) {
    final on = (_hour >= 12) == pm;
    final name = pm ? 'PM' : 'AM';
    return Semantics(
      selected: on,
      child: Press(
        onTap: () => setState(() => _hour = _hour % 12 + (pm ? 12 : 0)),
        label: name,
        radius: 8,
        child: Container(
          width: 56,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? accent : raised, borderRadius: BorderRadius.circular(8)),
          child: ExcludeSemantics(child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: bold.copyWith(fontSize: 14, color: on ? onAccent : ink)))),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final whole = MediaQuery.alwaysUse24HourFormatOf(context);
    String two(int v) => '$v'.padLeft(2, '0');
    return PuffDialog(
      title: 'Reminder time',
      content: SizedBox(
        height: 144,
        // Smaller, not cut off, on a very narrow screen.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
          height: 144,
          child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Wheel(
              name: 'Hour',
              count: whole ? 24 : 12,
              value: whole ? _hour : _hour % 12,
              said: (i) => whole ? two(i) : '${i == 0 ? 12 : i}',
              onChanged: (v) => setState(() => _hour = whole ? v : v + (_hour >= 12 ? 12 : 0)),
            ),
            Text(':', style: bold.copyWith(fontSize: 28, color: ink)),
            _Wheel(name: 'Minute', count: 60, value: _minute, said: two, onChanged: (v) => setState(() => _minute = v)),
            if (!whole) ...[
              const SizedBox(width: 12),
              Column(mainAxisAlignment: MainAxisAlignment.center, children: [_half(false), const SizedBox(height: 8), _half(true)]),
            ],
          ],
          ),
          ),
        ),
      ),
      actions: [
        ('Cancel', () => Navigator.pop(context), Kind.plain),
        ('Set', () => Navigator.pop(context, _hour * 60 + _minute), Kind.main),
      ],
    );
  }
}

class _Wheel extends StatefulWidget {
  const _Wheel({required this.name, required this.count, required this.value, required this.said, required this.onChanged});

  final String name;
  final int count;
  final int value;
  final String Function(int) said;
  final ValueChanged<int> onChanged;

  @override
  State<_Wheel> createState() => _WheelState();
}

class _WheelState extends State<_Wheel> {
  late final _at = FixedExtentScrollController(initialItem: widget.value);

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  var _focused = false;

  void _step(int by) => _at.animateToItem(_at.selectedItem + by, duration: Puff.off(context) ? const Duration(milliseconds: 1) : Puff.glide, curve: Puff.glideCurve);

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: widget.name,
    value: widget.said(widget.value),
    increasedValue: widget.said((widget.value + 1) % widget.count),
    decreasedValue: widget.said((widget.value - 1) % widget.count),
    onIncrease: () => _step(1),
    onDecrease: () => _step(-1),
    child: ExcludeSemantics(
      child: FocusableActionDetector(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowUp): _By(-1),
          SingleActivator(LogicalKeyboardKey.arrowDown): _By(1),
        },
        actions: {_By: CallbackAction<_By>(onInvoke: (i) => _step(i.by))},
        onShowFocusHighlight: (on) => setState(() => _focused = on),
        child: SizedBox(
        width: 72,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(height: 48, decoration: BoxDecoration(color: raised, borderRadius: BorderRadius.circular(8), border: _focused ? Border.all(color: accent, width: 2) : null)),
            ListWheelScrollView.useDelegate(
              controller: _at,
              itemExtent: 48,
              diameterRatio: 1.6,
              overAndUnderCenterOpacity: .35,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (i) {
                HapticFeedback.selectionClick();
                widget.onChanged(i % widget.count);
              },
              childDelegate: ListWheelChildLoopingListDelegate(
                children: [
                  for (var i = 0; i < widget.count; i++)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        // The near way round.
                        var by = (i - widget.value) % widget.count;
                        if (by > widget.count / 2) by -= widget.count;
                        _step(by);
                      },
                      child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(widget.said(i), style: bold.copyWith(fontSize: 28, color: ink)))),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    ),
  );
}

class _By extends Intent {
  const _By(this.by);
  final int by;
}

/// Every currency, found by its code or name. Pops the code.
class CurrencyDialog extends StatefulWidget {
  const CurrencyDialog({super.key, required this.current});

  final String current;

  @override
  State<CurrencyDialog> createState() => _CurrencyDialogState();
}

class _CurrencyDialogState extends State<CurrencyDialog> {
  var _typed = '';

  /// The chosen one and the common ones first, until something is typed.
  List<String> get _found {
    final q = _typed.trim().toLowerCase();
    if (q.isEmpty) return {widget.current, 'USD', 'EUR', 'GBP', 'PKR', 'INR', 'AED', 'SAR', ...currencies.keys}.toList();
    bool starts(String c) => c.toLowerCase().startsWith(q);
    final hits = [for (final e in currencies.entries) if (starts(e.key) || e.value.$2.toLowerCase().contains(q)) e.key];
    return [...hits.where(starts), ...hits.where((c) => !starts(c))];
  }

  Widget _row(String code) {
    final on = code == widget.current;
    return Semantics(
      selected: on,
      child: Press(
        onTap: () => Navigator.pop(context, code),
        label: '$code, ${currencies[code]!.$2}',
        radius: 8,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  Expanded(child: Text('$code  ${currencies[code]!.$2}', style: bold.copyWith(fontSize: 14, color: on ? accent : ink))),
                  if (on) const Glyph(Glyph.check, size: 16, color: accent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return PuffDialog(
      title: 'Currency',
      head: TextField(
        style: bold.copyWith(fontSize: 16, color: ink),
        contextMenuBuilder: fieldMenu,
        decoration: field(hint: 'Search currencies'),
        onChanged: (v) => setState(() => _typed = v),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            // Shorter where the keyboard leaves little room.
            height: (MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom - 300).clamp(96.0, 336.0),
            child: found.isEmpty
                ? const Center(child: Text('No currency by that name.', style: dim))
                : ListView.builder(padding: EdgeInsets.zero, itemCount: found.length, itemBuilder: (_, i) => _row(found[i])),
          ),
        ],
      ),
      actions: [('Cancel', () => Navigator.pop(context), Kind.plain)],
    );
  }
}
