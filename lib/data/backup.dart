/// Everything the app keeps, as one file that can move to another phone.
library;

import 'dart:typed_data';

import 'receipt.dart';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'subscription.dart';

typedef Backup = ({List<Subscription> items, Map<String, Object?> settings});

String writeBackup(Backup b, {List<Map<String, String>> receipts = const []}) => const JsonEncoder.withIndent(' ').convert({
  'app': 'subie',
  'version': 1,
  'subscriptions': [for (final s in b.items) s.toJson()],
  'settings': b.settings,
  if (receipts.isNotEmpty) 'receipts': receipts,
});

/// The most that receipt pictures may take of a backup, so that it still reads.
const maxReceiptText = 24 * 1024 * 1024;

/// The most one picture may be: 8 MB, as text.
const maxPictureText = 8 * 1024 * 1024 * 4 ~/ 3;

typedef ReceiptPicture = ({String id, DateTime charge, Uint8List jpg});

/// The receipt pictures a backup carries; one that can't be read is left out.
List<ReceiptPicture> backupReceipts(String text) {
  final out = <ReceiptPicture>[];
  try {
    final data = jsonDecode(text.startsWith('\uFEFF') ? text.substring(1) : text) as Map;
    // Far more than would fit a backup Subie wrote.
    for (final r in (data['receipts'] as List? ?? const []).take(2000)) {
      if (r case {'id': final String id, 'charge': final String charge, 'jpg': final String jpg} when jpg.length <= maxPictureText) {
        try {
          final bytes = base64Decode(jpg);
          // Only what starts as a JPEG does.
          if (bytes.length < 3 || bytes[0] != 0xFF || bytes[1] != 0xD8) continue;
          out.add((id: id, charge: DateTime.parse(charge), jpg: bytes));
        } on FormatException {
          continue;
        }
      }
    }
  } catch (_) {
    // The rest of the file has been read and judged already.
  }
  return out;
}

/// Writes a picture brought back by a restore. False if it couldn't.
Future<bool> putReceiptPicture(String name, Uint8List jpg) async {
  try {
    return await _files.invokeMethod<bool>('putReceipt', {'name': name, 'bytes': jpg}) ?? false;
  } catch (_) {
    return false;
  }
}

/// The whole file or nothing: one bad entry rejects it, so a restore never
/// lands half done. Throws [FormatException] with words for the screen.
Backup readBackup(String text) {
  // Some editors put a byte order mark in front.
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  const notOurs = FormatException("That file isn't a Subie backup.");
  const damaged = FormatException('That backup is damaged, so nothing was changed.');
  final Object? data;
  try {
    data = jsonDecode(text);
  } catch (_) {
    // Cut short, but recognisably ours.
    throw RegExp(r'"app"\s*:\s*"subie"').hasMatch(text) ? damaged : notOurs;
  }
  if (data is! Map || data['app'] != 'subie') throw notOurs;
  final version = data['version'];
  if (version is int && version > 1) throw const FormatException('That backup is from a newer Subie. Update the app first.');
  if (version != 1) throw damaged;
  try {
    final items = <String, Subscription>{};
    for (final j in data['subscriptions'] as List) {
      // Reading one puts this right, so it has to be looked at first.
      final people = (j as Map)['people'] ?? 1;
      if (people is! int || people < 1 || people > maxPeople) throw damaged;
      final s = Subscription.fromJson(j.cast<String, Object?>());
      // A logo that can't be decoded would break every screen that draws it.
      if (s.logo != null) base64Decode(s.logo!);
      if (!_sensible(s)) throw damaged;
      items[s.id] = s;
    }
    return (items: items.values.toList(), settings: (data['settings'] as Map? ?? {}).cast<String, Object?>());
  } catch (_) {
    throw damaged;
  }
}

/// What the form itself could have saved. A year far outside the calendar
/// would break the month screen for good.
bool _sensible(Subscription s) {
  bool date(DateTime d) => d.year >= 2000 && d.year <= 2100;
  return s.name.trim().isNotEmpty &&
      currencies.containsKey(s.currency) &&
      s.amount >= 0 &&
      s.amount <= maxAmount &&
      date(s.first) &&
      (s.paidTo == null || date(s.paidTo!)) &&
      (s.cancelled == null || date(s.cancelled!)) &&
      (s.cardEnds == null || date(s.cardEnds!)) &&
      (s.checked == null || date(s.checked!)) &&
      s.payments.length <= maxPayments &&
      s.skipped.length <= maxPayments &&
      s.skipped.every(date) &&
      s.passed.length <= maxPayments &&
      s.passed.every(date) &&
      s.payments.every((p) => date(p.charge) && currencies.containsKey(p.currency) && p.amount >= 0 && p.amount <= maxAmount * (1 + maxTax / 100)) &&
      s.earlier.every((p) => date(p.until) && (p.first == null || date(p.first!)) && currencies.containsKey(p.currency) && p.amount >= 0 && p.amount <= maxAmount && p.tax >= 0 && p.tax <= maxTax) &&
      s.reminders.every((d) => d >= 0 && d <= 365) &&
      s.pauses.every((p) => date(p.from) && (p.to == null || date(p.to!)));
}

/// Every subscription as a table for Excel or Sheets.
String writeCsv(List<Subscription> items, Rates rates, DateTime today) {
  String cell(Object? v) {
    var t = '${v ?? ''}';
    // A spreadsheet would run these as formulas.
    if (v is String && t.startsWith(RegExp(r'[=+\-@\t\r]'))) t = "'$t";
    return t.contains(RegExp(r'[",\r\n]')) ? '"${t.replaceAll('"', '""')}"' : t;
  }

  String day(DateTime? d) => d == null ? '' : d.toIso8601String().substring(0, 10);
  return [
    ['Name', 'Price', 'Currency', 'Billed', 'Split between', 'Bank charges %', 'Your share', 'Your share in $home', 'Status', 'Next payment', 'Started', 'Category', 'List', 'Pay with', 'Description', 'Counted from', 'Paused on', 'Cancelled on', 'Skipped'],
    for (final s in items)
      [
        s.name,
        s.amount,
        s.currency,
        switch (s.cycle) { Cycle.monthly => 'Monthly', Cycle.yearly => 'Yearly', Cycle.once => 'One-time', Cycle.custom => 'Every ${s.everyDays} days' },
        s.people,
        s.tax,
        double.parse(s.share.toStringAsFixed(mils.contains(s.currency) ? 3 : 2)),
        toHome(s.share, s.currency, rates),
        s.cancelled != null ? 'Cancelled' : s.paused ? 'Paused' : 'Active',
        day(s.next(today)),
        day(s.start),
        s.category,
        s.list,
        s.payWith,
        s.note,
        day(s.first),
        day(s.paused ? s.pauses.last.from : null),
        day(s.cancelled),
        s.skipped.map(day).join('; '),
      ],
  ].map((row) => row.map(cell).join(',')).join('\r\n');
}

/// Android's own file picker (SubieActivity.kt); no plugin needed.
const _files = MethodChannel('subie/files');

/// False if the picker was closed without choosing.
Future<bool> saveFile(String name, String text, {String type = 'application/json'}) async =>
    await _files.invokeMethod<bool>('save', {'name': name, 'text': text, 'type': type}) ?? false;

/// A folder that stays allowed, for automatic backups. Null if the picker was
/// closed without choosing.
Future<({String uri, String name})?> pickFolder() async {
  final got = await _files.invokeMapMethod<String, String>('folder');
  return got == null ? null : (uri: got['uri']!, name: got['name'] ?? 'your folder');
}

/// [fresh] is the first write to a folder: what is already there is set aside
/// first. A folder that never answers is given up on.
Future<void> writeToFolder(String folder, String name, String text, {bool fresh = false}) => _files
    .invokeMethod<void>('keep', {'folder': folder, 'name': name, 'text': text, 'fresh': fresh})
    .timeout(const Duration(seconds: 30));

Future<void> forgetFolder(String folder) => _files.invokeMethod<void>('forget', {'folder': folder});

/// Whether this is the first start of this install; null off the phone.
Future<bool?> freshInstall() async {
  try {
    return await _files.invokeMethod<bool>('fresh');
  } catch (_) {
    return null;
  }
}

/// The lines of text on a picture, and where each stands: one picked from the
/// phone, or the one [shared] to the app. Null if the picker was closed without
/// choosing.
Future<List<Seen>?> scanPicture({bool shared = false}) async {
  final got = await _files.invokeListMethod<Map<Object?, Object?>>(shared ? 'shared' : 'scan');
  return got == null
      ? null
      : [
          for (final m in got)
            (
              text: m['text'] as String,
              left: (m['left'] as num).toDouble(),
              top: (m['top'] as num).toDouble(),
              right: (m['right'] as num).toDouble(),
              bottom: (m['bottom'] as num).toDouble(),
            ),
        ];
}

/// Keeps the picture read last as [name], where only this app can see it and
/// Android's own backup never looks. False if it couldn't.
Future<bool> keepReceipt(String name) async {
  try {
    return await _files.invokeMethod<bool>('keepReceipt', {'name': name}) ?? false;
  } catch (_) {
    return false;
  }
}

/// Null if it is gone.
Future<Uint8List?> readReceiptPicture(String name) async {
  try {
    return await _files.invokeMethod<Uint8List>('receipt', {'name': name});
  } catch (_) {
    return null;
  }
}

/// Deletes every kept picture not named in [keep].
Future<void> sweepReceiptPictures(List<String> keep) async {
  try {
    await _files.invokeMethod<void>('sweepReceipts', {'keep': keep});
  } catch (_) {
    // Off the phone there is nothing to delete.
  }
}

/// Offers a PNG to other apps.
Future<void> shareImage(Uint8List bytes) => _files.invokeMethod<void>('shareImage', {'bytes': bytes});

/// Null if the picker was closed without choosing.
Future<String?> openFile() => _files.invokeMethod<String>('open');
