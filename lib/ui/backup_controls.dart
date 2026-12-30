/// "Back up" and "Restore" in Settings.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/backup.dart';
import '../data/store.dart';
import '../data/subscription.dart';
import '../puff/puff.dart';
import 'lock.dart';
import 'parts.dart';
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
    final saved = await saveFile('subie-${t.year}-${two(t.month)}-${two(t.day)}.json', writeBackup(store.backup()));
    return saved ? 'Saved ${_count(store.items.length)}.' : null;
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
          ActionRows(radius: 8, [_row(on ? 'Change folder' : 'Choose a folder', _chooseFolder), if (on) _row('Turn off', _stopAuto)]),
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
      // Each part follows the box in.
      Widget part(int i, Widget child) =>
          Reveal(index: i, time: const Duration(milliseconds: 200), step: 13, rise: 8, scale: 1, child: child);
      final choice = await showPuffDialog<bool>(
        context,
        (context) => AlertDialog(
          // Large text must be able to reach the end of the explanation.
          scrollable: true,
          title: part(0, Text('Restore ${_count(found.items.length)}?')),
          content: part(
            1,
            const Text(
              'Add keeps what you have and updates the ones in the backup. '
              'Replace removes what you have, and takes the settings from the backup too.',
            ),
          ),
          actions: [
            part(2, TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))),
            part(2, TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace'))),
            part(2, TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Add'))),
          ],
        ),
      );
      if (choice == null) return null;
      replace = choice;
    }
    final before = replace && store.items.isNotEmpty ? store.backup() : null;
    await store.restore(found, replace: replace);
    // What was deleted before belongs to the list as it was.
    clearUndo();
    _before = before;
    return 'Restored ${_count(found.items.length)}.';
  }

  Future<String?> _undo() async {
    await store.restore(_before!, replace: true);
    _before = null;
    return 'Put back as it was.';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 8),
      ActionRows(radius: 8, [_row('Back up', _backUp), _row('Restore', _restore), _row('Export to CSV', _export), if (_before != null) _row('Undo restore', _undo)]),
      const SizedBox(height: 8),
      const Text('Saves your subscriptions to a file you choose. Keep a copy somewhere other than this phone.', style: dim),
      const SizedBox(height: 16),
      _auto(),
      if (_said != null) Said(_said!),
    ],
  );
}
