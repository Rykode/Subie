/// Your own lists and categories: the chips in Settings, and naming one.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/store.dart';
import '../puff/puff.dart';
import 'parts.dart';
import 'theme.dart';

String _word(Group g) => g == Group.list ? 'list' : 'category';

/// Makes one and returns its name; null if thought better of.
Future<String?> newGroup(BuildContext context, Store store, Group group) async {
  final name = await showPuffDialog<String>(context, (_) => _NameDialog(store: store, group: group));
  if (name == null) return null;
  await store.addGroup(group, name);
  return name;
}

/// Renames or deletes one.
Future<void> _editGroup(BuildContext context, Store store, Group group, String old) async {
  final name = await showPuffDialog<String>(context, (_) => _NameDialog(store: store, group: group, old: old));
  if (name == null) return;
  // An empty name is the Delete button.
  name.isEmpty ? await store.removeGroup(group, old) : await store.renameGroup(group, old, name);
}

class GroupControls extends StatelessWidget {
  const GroupControls({super.key, required this.store, required this.group});

  final Store store;
  final Group group;

  Widget _chip(String label, String text, VoidCallback onTap, {Color color = ink}) => Pill(
    label: label,
    color: const Color(0x1FFFFFFF),
    onTap: onTap,
    child: Text(text, overflow: TextOverflow.ellipsis, style: bold.copyWith(fontSize: 14, color: color)),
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
              _chip('Edit ${_word(group)} $name', name, () => _editGroup(context, store, group, name)),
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
    Navigator.pop(context, name);
  }

  // Each part follows the box in.
  Widget _part(int i, Widget child) =>
      Reveal(index: i, time: const Duration(milliseconds: 200), step: 13, rise: 8, scale: 1, child: child);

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
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: _part(0, Text('${widget.old == null ? 'New' : 'Edit'} ${_word(widget.group)}')),
    content: _part(
      1,
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(maxGroupName)],
            decoration: InputDecoration(hintText: 'Name', errorText: _problem, errorMaxLines: 3),
            onSubmitted: (_) => _save(),
          ),
          if (_moves != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_moves!, style: dim)),
        ],
      ),
    ),
    actions: [
      _part(2, TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))),
      // The last one of a kind stays.
      if (widget.old != null && widget.store.groups(widget.group).length > 1)
        _part(2, TextButton(onPressed: () => Navigator.pop(context, ''), style: TextButton.styleFrom(foregroundColor: danger), child: const Text('Delete'))),
      _part(2, TextButton(onPressed: _save, child: const Text('Save'))),
    ],
  );
}
