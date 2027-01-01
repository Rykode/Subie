/// Your own lists and categories: the chips in Settings, and naming one.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/store.dart';
import '../puff/puff.dart';
import 'parts.dart';
import 'kit.dart';
import 'feel.dart';
import 'theme.dart';

String _word(Group g) => g == Group.list ? 'list' : 'category';

/// Makes one and returns its name; null if thought better of.
Future<String?> newGroup(BuildContext context, Store store, Group group) async {
  final got = await showPuffDialog<_Named>(context, (_) => _NameDialog(store: store, group: group));
  if (got == null) return null;
  await store.addGroup(group, got.name);
  await store.setTint(group, got.name, got.colour);
  return got.name;
}

/// What the dialog answers: the name, empty to delete, and its colour.
typedef _Named = ({String name, String? colour});

/// Renames or deletes one.
Future<void> _editGroup(BuildContext context, Store store, Group group, String old) async {
  final got = await showPuffDialog<_Named>(context, (_) => _NameDialog(store: store, group: group, old: old));
  if (got == null) return;
  // An empty name is the Delete button.
  if (got.name.isEmpty) {
    Buzz.gone();
    return store.removeGroup(group, old);
  }
  await store.renameGroup(group, old, got.name);
  await store.setTint(group, got.name, got.colour);
}

class GroupControls extends StatelessWidget {
  const GroupControls({super.key, required this.store, required this.group});

  final Store store;
  final Group group;

  Widget _chip(String label, String text, VoidCallback onTap, {Color color = ink, String? mark}) => Pill(
    label: label,
    color: const Color(0x1FFFFFFF),
    onTap: onTap,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mark != null) Container(width: 8, height: 8, margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: tintColours[mark], shape: BoxShape.circle)),
        Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: bold.copyWith(fontSize: 14, color: color))),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(group == Group.list ? 'Lists' : 'Categories', style: dim),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final name in store.groups(group))
              _chip('Edit ${_word(group)} $name', name, () => _editGroup(context, store, group, name), mark: store.tints(group)[name]),
            _chip('New ${_word(group)}', '+ New', () => newGroup(context, store, group), color: accent),
          ],
        ),
      ],
    ),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.store, required this.group, this.old});

  final Store store;
  final Group group;
  final String? old;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.old ?? '');
  String? _problem;
  late String? _colour = widget.store.tints(widget.group)[widget.old];

  /// One colour to pick, or none.
  Widget _swatch(String? key) {
    final picked = _colour == key;
    return Semantics(
      selected: picked,
      child: Press(
        onTap: () {
          Buzz.pick();
          setState(() => _colour = key);
        },
        label: key == null ? 'No colour' : 'Colour ${Store.tintNames[key]}',
        radius: 22,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnimatedContainer(
              duration: Puff.off(context) ? Duration.zero : Puff.glide,
              curve: Puff.glideCurve,
              width: picked ? 32 : 24,
              height: picked ? 32 : 24,
              decoration: BoxDecoration(
                color: key == null ? raised : tintColours[key],
                shape: BoxShape.circle,
                border: Border.all(color: picked ? ink : Colors.transparent, width: 2),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final taken = widget.store.groups(widget.group).any((n) => n != widget.old && n.toLowerCase() == name.toLowerCase());
    // Zero-width characters alone would look like nothing.
    final blank = name.replaceAll(RegExp('[\u200B-\u200D\u2060\uFEFF]'), '').isEmpty;
    // The menus use these two themselves.
    final used = const ['all subs', 'all lists', '+ new'].contains(name.toLowerCase());
    if (blank || taken || used) {
      return setState(() => _problem = blank ? 'Give it a name.' : taken ? 'You already have that one.' : 'That name is used by the menu.');
    }
    Navigator.pop<_Named>(context, (name: name, colour: _colour));
  }

  /// What deleting would move, and where.
  String? get _moves {
    final old = widget.old;
    if (old == null) return null;
    final others = widget.store.groups(widget.group).where((n) => n != old);
    if (others.isEmpty) return null;
    final n = widget.store.countIn(widget.group, old);
    if (n == 0) return null;
    return 'If deleted, ${n == 1 ? 'its subscription moves' : 'its $n subscriptions move'} to ${others.first}.';
  }

  @override
  Widget build(BuildContext context) => PuffDialog(
    title: '${widget.old == null ? 'New' : 'Edit'} ${_word(widget.group)}',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(maxGroupName)],
          style: bold.copyWith(fontSize: 16, color: ink),
          contextMenuBuilder: fieldMenu,
          decoration: field(hint: 'Name', error: _problem),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 8),
        Wrap(children: [_swatch(null), for (final key in Store.tintNames.keys) _swatch(key)]),
        if (_moves != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_moves!, style: dim)),
      ],
    ),
    actions: [
      ('Cancel', () => Navigator.pop(context), Kind.plain),
      // The last one of a kind stays.
      if (widget.old != null && widget.store.groups(widget.group).length > 1) ('Delete', () => Navigator.pop<_Named>(context, (name: '', colour: null)), Kind.danger),
      ('Save', _save, Kind.main),
    ],
  );
}
