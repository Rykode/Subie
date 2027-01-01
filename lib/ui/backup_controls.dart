/// Backing up, restoring and moving tables in and out, in Settings.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/backup.dart';
import '../data/import.dart';
import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'lock.dart';
import 'parts.dart';
import 'service_icon.dart';
import 'controls.dart';
import 'kit.dart';
import 'feel.dart';
import 'theme.dart';
import 'toast.dart';

class BackupControls extends StatefulWidget {
  const BackupControls({super.key, required this.store});

  final Store store;

  @override
  State<BackupControls> createState() => _BackupControlsState();
}

class _BackupControlsState extends State<BackupControls> {
  String? _said;
  var _busy = false;

  /// What was there before the last Replace, while this screen is open.
  Backup? _before;
  var _marks = <String, String>{};

  /// The ones the last import added, while this screen is open.
  Set<String>? _added;
  var _newGroups = <(Group, String)>[];

  /// Enough to see a wrong date or billing before saying yes.
  String _line(Subscription s) {
    final often = switch (s.cycle) { Cycle.monthly => 'monthly', Cycle.yearly => 'yearly', Cycle.once => 'once', Cycle.custom => 'every ${s.everyDays} days' };
    final next = s.next(store.today) ?? s.first;
    final when = s.cancelled != null ? 'cancelled' : s.paused ? 'paused' : '${shortDate(next)} ${next.year}';
    return '${s.name}: ${money(s.amount, s.currency)} $often, $when';
  }

  Store get store => widget.store;

  static String _count(int n) => '$n ${n == 1 ? 'subscription' : 'subscriptions'}';

  /// One at a time, and whatever goes wrong is said under the buttons.
  Future<void> _run(Future<String?> Function() work) async {
    if (_busy) return;
    _busy = true;
    String? said;
    try {
      said = await work();
    } on MissingPluginException {
      said = 'Backups only work on your phone.';
    } on PlatformException catch (e) {
      said = e.message ?? "Couldn't use that file.";
    } on FormatException catch (e) {
      said = e.message;
    } catch (e) {
      debugPrint('Backup failed: $e');
      said = "Couldn't finish. Check your subscriptions and try again.";
    }
    _busy = false;
    steppingOut = false;
    if (mounted) setState(() => _said = said);
  }

  Future<String?> _backUp() async {
    final t = store.today;
    String two(int v) => '$v'.padLeft(2, '0');
    steppingOut = true;
    final saved = await saveFile('subie-${t.year}-${two(t.month)}-${two(t.day)}.json', await store.backupText());
    final left = store.receiptsLeftOut;
    return saved ? 'Saved ${_count(store.items.length)}.${left > 0 ? ' $left older receipt ${left == 1 ? 'picture' : 'pictures'} did not fit.' : ''}' : null;
  }

  Future<String?> _export() async {
    final t = store.today;
    String two(int v) => '$v'.padLeft(2, '0');
    steppingOut = true;
    // The mark tells Excel the text is UTF-8.
    final saved = await saveFile('subie-${t.year}-${two(t.month)}-${two(t.day)}.csv', '\uFEFF${writeCsv(store.items, store.rates, t)}', type: 'text/csv');
    return saved ? 'Exported ${_count(store.items.length)}.' : null;
  }

  Future<String?> _chooseFolder() async {
    steppingOut = true;
    final folder = await pickFolder();
    steppingOut = false;
    if (folder == null) return null;
    await store.setAutoFolder(folder.uri, folder.name);
    // Not waited for: a slow folder must not hold the other buttons.
    unawaited(store.autoBackup());
    return null;
  }

  Future<String?> _stopAuto() async {
    await store.setAutoFolder(null);
    return 'Automatic backup is off. The files already saved stay.';
  }

  (String, VoidCallback, Color) _row(String text, Future<String?> Function() work) => (text, () => _run(work), ink);

  Widget _auto() => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final on = store.autoFolder != null;
      final at = store.autoBackedUp;
      final state = !on
          ? 'Saves a fresh file to a folder you choose whenever something changes. The last 7 days are kept.'
          : store.autoFailed
          ? "Couldn't save to ${store.autoFolderName}. Choose the folder again."
          : 'Saving to ${store.autoFolderName}. ${at == null ? 'Nothing saved yet.' : 'Last saved ${shortDate(at)} ${at.year}.'}';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Automatic backup', style: bold.copyWith(fontSize: 14)),
          const SizedBox(height: 8),
          ActionRows(radius: 6, [_row(on ? 'Change folder' : 'Choose a folder', _chooseFolder), if (on) _row('Turn off', _stopAuto)]),
          const SizedBox(height: 8),
          Semantics(liveRegion: on, child: Text(state, style: dim)),
        ],
      );
    },
  );

  Future<String?> _restore() async {
    steppingOut = true;
    final text = await openFile();
    steppingOut = false;
    if (text == null) return null;
    final found = readBackup(text);
    if (!mounted) return null;
    var replace = false;
    // With nothing saved there's nothing to choose between.
    if (store.items.isEmpty) {
      replace = true;
    } else {
      final choice = await showPuffDialog<bool>(
        context,
        (context) => PuffDialog(
          title: 'Restore ${_count(found.items.length)}?',
          content: const Text(
            'Add keeps what you have and updates the ones in the backup. '
            'Replace removes what you have, and takes the settings from the backup too.',
          ),
          actions: [
            ('Cancel', () => Navigator.pop(context), Kind.plain),
            ('Replace', () => Navigator.pop(context, true), Kind.danger),
            ('Add', () => Navigator.pop(context, false), Kind.main),
          ],
        ),
      );
      if (choice == null) return null;
      replace = choice;
    }
    final before = replace && store.items.isNotEmpty ? store.backup() : null;
    final marks = store.receiptMarks;
    await store.restore(found, replace: replace);
    final lost = await store.restoreReceipts(backupReceipts(text));
    // What was deleted before belongs to the list as it was.
    clearUndo();
    _before = before;
    _marks = marks;
    _added = null;
    return 'Restored ${_count(found.items.length)}.${lost > 0 ? " $lost receipt ${lost == 1 ? 'picture' : 'pictures'} couldn't be saved." : ''}';
  }

  Future<String?> _import() async {
    steppingOut = true;
    final text = await openFile();
    steppingOut = false;
    if (text == null) return null;
    final found = readCsv(
      text,
      today: store.today,
      icon: iconFor,
      have: store.items,
      reminders: store.defaultReminders,
      bankTax: store.bankTax,
      payWith: store.defaultPay,
      lists: store.groups(Group.list),
      categories: store.groups(Group.category),
    );
    if (!mounted) return null;
    final left = found.skipped.length;
    // A long list of reasons would push the buttons off the screen.
    final why = [...found.skipped.take(5), if (left > 5) 'and ${left - 5} more'].join('\n');
    if (found.items.isEmpty) return 'Nothing added.\n$why';
    final n = found.items.length;
    final names = [
      for (final s in found.items.take(8)) _line(s),
      if (n > 8) 'and ${n - 8} more',
    ].join('\n');
    final about = [
      names,
      if (left > 0) 'Left out:\n$why',
      if (found.unread.isNotEmpty) 'Columns not read: ${found.unread.take(6).join(', ')}',
    ].join('\n\n');
    final sure = await showPuffDialog<bool>(
      context,
      (context) => PuffDialog(
        title: 'Add ${_count(n)}?',
        content: Text(about),
        actions: [
          ('Cancel', () => Navigator.pop(context), Kind.plain),
          ('Add', () => Navigator.pop(context, true), Kind.main),
        ],
      ),
    );
    if (sure != true) return null;
    final groups = {for (final g in Group.values) g: store.groups(g).toSet()};
    await store.restore((items: found.items, settings: const {}), replace: false);
    // A delete still waiting to be undone would now bring back a second copy.
    clearUndo();
    _newGroups = [for (final g in Group.values) for (final name in store.groups(g)) if (!groups[g]!.contains(name)) (g, name)];
    _added = {for (final s in found.items) s.id};
    _before = null;
    unawaited(store.refreshRates(ifStale: true));
    return 'Added ${_count(n)}.${left == 0 ? '' : ' Left out $left.'}';
  }

  Future<String?> _undoImport() async {
    Buzz.pick();
    await store.removeAll(_added!);
    for (final (g, name) in _newGroups) {
      if (store.countIn(g, name) == 0) await store.removeGroup(g, name);
    }
    _added = null;
    return 'Removed the imported ones.';
  }

  Future<String?> _undo() async {
    Buzz.pick();
    await store.restore(_before!, replace: true);
    await store.putReceiptMarks(_marks);
    _before = null;
    return 'Put back as it was.';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 8),
      ActionRows(radius: 6, [_row('Back up', _backUp), _row('Restore', _restore), _row('Export to CSV', _export), _row('Import from CSV', _import), if (_before != null) _row('Undo restore', _undo), if (_added != null) _row('Undo import', _undoImport)]),
      const SizedBox(height: 8),
      const Text('Saves your subscriptions to a file you choose. Keep a copy somewhere other than this phone. A CSV to import needs Name and Price columns.', style: dim),
      MergeSemantics(
        child: SettingLine('Include receipt pictures', Toggle(value: store.receiptsInBackup, onChanged: store.setReceiptsInBackup)),
      ),
      const Text('They can show card and transaction numbers, so keep such a backup somewhere private. A CSV never has them.', style: dim),
      const SizedBox(height: 16),
      _auto(),
      if (_said != null) Said(_said!),
    ],
  );
}
