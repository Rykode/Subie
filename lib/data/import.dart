/// Subscriptions from a table: Subie's own export, or a sheet typed by hand.
library;

import 'package:flutter/widgets.dart' show StringCharacters;

import 'subscription.dart';

/// What a file holds: the ones to add, why each other row was left out, and
/// the headings nothing was read from.
typedef Imported = ({List<Subscription> items, List<String> skipped, List<String> unread});

const maxImport = 500;
const _maxText = 500000;
const _maxName = 40;
const _maxGroup = 24;
const _maxNote = 500;

/// The headings each thing may go by, in lower case.
const _headings = {
  'name': ['name', 'subscription', 'service'],
  'price': ['price', 'amount', 'cost'],
  'currency': ['currency', 'currency code', 'curr', 'ccy'],
  'billed': ['billed', 'cycle', 'billing', 'billing cycle', 'billing period', 'period', 'interval', 'recurrence', 'frequency'],
  'people': ['split between', 'people'],
  'tax': ['bank charges %', 'bank charges'],
  'status': ['status'],
  'next': ['next payment', 'next charge', 'next billing date', 'next billing', 'next due', 'due date', 'renewal date', 'renewal', 'renews', 'date'],
  'started': ['started', 'first payment', 'start date'],
  'counted': ['counted from'],
  'pausedOn': ['paused on'],
  'cancelledOn': ['cancelled on'],
  'skipped': ['skipped'],
  'category': ['category'],
  'list': ['list'],
  'pay': ['pay with', 'payment method'],
  'note': ['description', 'note', 'notes'],
};

/// The export's own, which follow from the others.

/// Rows of cells, with quoted cells that may hold commas and line breaks.
List<List<String>> _table(String text) {
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  // Excel writes semicolons or tabs in some countries.
  final head = text.split(RegExp(r'[\r\n]')).first;
  final split = [',', ';', '\t'].reduce((a, b) => head.split(b).length > head.split(a).length ? b : a);
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  // Kept as a flag: looking through the cell at every quote would crawl.
  var blank = true;
  var line = 1, opened = 1;
  void endCell() {
    row.add(cell.toString().trim());
    cell.clear();
    blank = true;
  }

  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == '\n') line++;
    if (quoted) {
      if (c != '"') {
        cell.write(c);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"' && blank) {
      cell.clear();
      quoted = true;
      blank = false;
      opened = line;
    } else if (c == split) {
      endCell();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      endCell();
      rows.add(row);
      row = [];
    } else {
      cell.write(c);
      if (c.trim().isNotEmpty) blank = false;
    }
  }
  // Everything after it would have ended up inside one cell.
  if (quoted) throw FormatException('A quote mark on line $opened is never closed, so nothing was imported.');
  if (cell.isNotEmpty || row.isNotEmpty) {
    endCell();
    rows.add(row);
  }
  return rows;
}

/// "Rs 1,100", "$9.99", "12,50/-". Null when it is not a price, a minus or
/// brackets included.
double? priceNumber(String text) {
  final whole = text.trim().replaceFirst(RegExp(r'[/,.]-$'), '');
  // One run of figures: "5 for 2" is not 52. A point after letters, as in
  // "Rs.500", is theirs and not a decimal one.
  final found = RegExp(r'(?<!\p{L})\.?\d[\d.,]*|\d[\d.,]*', unicode: true).allMatches(whole).toList();
  if (found.length != 1) return null;
  final beside = whole.substring(0, found.single.start) + whole.substring(found.single.end);
  if (beside.contains(RegExp(r'[\-−()]'))) return null;
  var t = found.single[0]!.replaceFirst(RegExp(r'[.,]+$'), '');
  if (RegExp(r'^[1-9]\d{0,2}(\.\d{3})+(,\d{1,2})?$').hasMatch(t)) {
    // Some countries group with points: 1.100,50.
    t = t.replaceAll('.', '').replaceFirst(',', '.');
  } else if (RegExp(r'^\d+,\d{1,2}$').hasMatch(t)) {
    t = t.replaceFirst(',', '.');
  } else if (RegExp(r'^\d{1,3}(,\d{2,3})+(\.\d+)?$').hasMatch(t)) {
    t = t.replaceAll(',', '');
  }
  return RegExp(r'^(\d+(\.\d+)?|\.\d+)$').hasMatch(t) ? double.parse(t) : null;
}

/// Currencies with a thousand small units, where "4.500" is four and a half.
double? amountIn(String? code, String written, double? read) {
  if (!const ['BHD', 'IQD', 'JOD', 'KWD', 'LYD', 'OMR', 'TND'].contains(code)) return read;
  final found = RegExp(r'(?<![\d.,])\d{1,3}\.\d{3}(?![\d.,])').firstMatch(written);
  return found == null || read == null ? read : double.parse(found[0]!);
}

/// How each currency may be written beside a price or in its column.
const _marks = {
  'RS': 'PKR', '₨': 'PKR', r'$': 'USD', r'US$': 'USD', r'CA$': 'CAD', r'C$': 'CAD', r'A$': 'AUD', r'AU$': 'AUD',
  '€': 'EUR', '£': 'GBP', '¥': 'JPY', 'CN¥': 'CNY', 'RMB': 'CNY', '₹': 'INR', '₺': 'TRY', 'TL': 'TRY',
};

/// Signs that several currencies are written with.
const _shared = {
  'RS': {'PKR', 'INR', 'LKR', 'NPR', 'MUR', 'SCR'},
  '₨': {'PKR', 'INR', 'LKR', 'NPR', 'MUR', 'SCR'},
  r'$': {'AUD', 'ARS', 'BBD', 'BMD', 'BND', 'BSD', 'BZD', 'CAD', 'CLP', 'COP', 'CUP', 'DOP', 'FJD', 'GYD', 'HKD', 'JMD', 'KYD', 'LRD', 'MXN', 'NAD', 'NZD', 'SBD', 'SGD', 'SRD', 'TTD', 'TWD', 'UYU', 'XCD'},
  '¥': {'CNY'},
};

/// The currency of what is written besides the figures; rupees for nothing,
/// and null for one that isn't known, which must never pass as another.
String? currencyOf(String written) {
  final mark = written.toUpperCase().replaceAll(RegExp(r'[\d\s.,()/\-−]'), '');
  if (mark.isEmpty) return home;
  // "Rs", "$" or "¥" is the chosen currency's where it is written that way.
  if (mark == currencies[home]!.$1.toUpperCase() || (_shared[mark]?.contains(home) ?? false)) return home;
  if (currencies.containsKey(mark)) return mark;
  if (_marks[mark] case final code?) return code;
  for (final e in currencies.entries) {
    if (e.value.$1.toUpperCase() == mark) return e.key;
  }
  return null;
}

final _slashed = RegExp(r'^(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2}|\d{4})$');

/// 2027-01-31, 31/1/2027 or 31 Jan 2027. Null when it is not a real day.
DateTime? dayOf(String text, {required bool monthFirst}) {
  int? y, m, d;
  if (RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(text) case final iso?) {
    (y, m, d) = (int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
  } else if (_slashed.firstMatch(text) case final s?) {
    final a = int.parse(s[1]!), b = int.parse(s[2]!);
    (m, d) = monthFirst ? (a, b) : (b, a);
    y = int.parse(s[3]!);
    if (y < 100) y += 2000;
  } else if (RegExp(r'^(\d{1,2})[ \-]([A-Za-z]{3,})[ \-,]+(\d{4})$').firstMatch(text) case final w?) {
    d = int.parse(w[1]!);
    final word = w[2]!.toLowerCase();
    final at = months.indexWhere((n) => n.toLowerCase().startsWith(word));
    if (at >= 0) m = at + 1;
    y = int.parse(w[3]!);
  }
  if (y == null || m == null || d == null || y < 2000 || y > 2100) return null;
  final made = DateTime(y, m, d);
  // 31 February would roll over into March.
  return made.month == m && made.day == d ? made : null;
}

(Cycle, int)? _billed(String text) {
  final t = text.toLowerCase().trim();
  if (t.isEmpty || t == 'monthly' || t == 'month') return (Cycle.monthly, 30);
  if (t == 'yearly' || t == 'annual' || t == 'annually' || t == 'year') return (Cycle.yearly, 30);
  if (t == 'one-time' || t == 'one time' || t == 'once') return (Cycle.once, 30);
  if (t == 'weekly' || t == 'week') return (Cycle.custom, 7);
  final every = int.tryParse(RegExp(r'^every (\d+) days?$').firstMatch(t)?[1] ?? '');
  return every == null || every < 1 || every > maxDays ? null : (Cycle.custom, every);
}

String _short(String t) => t.characters.length > 20 ? '${t.characters.take(20)}…' : t;

/// Throws [FormatException] with words for the screen when the whole file is
/// no use. [icon] picks the drawing for a name.
Imported readCsv(
  String text, {
  required DateTime today,
  required String Function(String) icon,
  required Iterable<Subscription> have,
  List<int> reminders = const [1],
  double bankTax = 0,
  String payWith = 'Bank card',
  Iterable<String> lists = const [],
  Iterable<String> categories = const [],
}) {
  if (text.length > _maxText) throw const FormatException('That file is too large to import.');
  final rows = _table(text);
  const unreadable = FormatException('No subscriptions found. The first row needs a Name and a Price heading.');
  if (rows.isEmpty) throw unreadable;
  final heads = [for (final h in rows.first) h.toLowerCase()];
  final at = <String, int>{};
  for (final e in _headings.entries) {
    for (final word in e.value) {
      final i = heads.indexOf(word);
      if (i >= 0) {
        at[e.key] = i;
        break;
      }
    }
  }
  if (!at.containsKey('name') || !at.containsKey('price')) throw unreadable;
  final unread = [
    for (final (i, h) in rows.first.indexed)
      if (h.isNotEmpty && !at.containsValue(i) && !heads[i].startsWith('your share')) _short(h),
  ];

  String cell(List<String> row, String key) {
    final i = at[key];
    final t = i == null || i >= row.length ? '' : row[i];
    // The export puts a mark before what a spreadsheet would run.
    return RegExp(r"^'[=+\-@]").hasMatch(t) ? t.substring(1) : t;
  }

  const dates = ['next', 'started', 'counted', 'pausedOn', 'cancelledOn'];
  // A spreadsheet may have rewritten the dates; one day above 12 in second
  // place shows the month is written first.
  final monthFirst = rows.skip(1).any((r) => dates.any((k) {
    final s = _slashed.firstMatch(cell(r, k));
    return s != null && int.parse(s[2]!) > 12;
  }));

  // The same service may be in two lists.
  String key(String name, String list) => '${name.trim().toLowerCase()}|${list.toLowerCase()}';
  final had = {for (final s in have) key(s.name, s.list)};
  // A row that names no list is matched by name alone.
  final hadName = {for (final s in have) s.name.trim().toLowerCase()};
  final met = <String>{};
  final ids = {for (final s in have) s.id};
  var stamp = DateTime.now().microsecondsSinceEpoch;
  final known = {'list': [...lists], 'category': [...categories]};
  final items = <Subscription>[];
  final skipped = <String>[];

  /// The list or category as the app already spells it.
  String group(String kind, String written, String otherwise) {
    var g = written.characters.take(_maxGroup).toString().trim();
    final blank = g.replaceAll(RegExp('[\\u200B-\\u200D\\u2060\\uFEFF]'), '').isEmpty;
    // The menus use these themselves.
    if (blank || const ['all subs', 'all lists', '+ new'].contains(g.toLowerCase())) g = otherwise;
    final same = known[kind]!.where((n) => n.toLowerCase() == g.toLowerCase());
    if (same.isNotEmpty) return same.first;
    known[kind]!.add(g);
    return g;
  }

  for (var n = 1; n < rows.length; n++) {
    final row = rows[n];
    if (row.every((c) => c.isEmpty)) continue;
    var name = cell(row, 'name').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (name.characters.length > _maxName) name = name.characters.take(_maxName).toString().trim();
    if (!RegExp(r'[\p{L}\p{N}\p{S}\p{P}]', unicode: true).hasMatch(name)) name = '';
    void skip(String why) => skipped.add('${name.isEmpty ? 'Row ${n + 1}' : name}: $why');

    final written = cell(row, 'price');
    final price = priceNumber(written);
    final column = cell(row, 'currency');
    // Words beside the figure that are no currency, "per 3 months", say the
    // price means something else.
    final beside = currencyOf(written);
    final charges = cell(row, 'tax').replaceAll(RegExp(r'[%\s]'), '').replaceFirst(',', '.');
    final percent = charges.isEmpty ? null : double.tryParse(charges);
    final currency = column.isEmpty ? beside : currencyOf(column);
    final amount = amountIn(currency, written, price);
    final billed = _billed(cell(row, 'billed'));
    final date = {for (final k in dates) k: dayOf(cell(row, k), monthFirst: monthFirst)};
    final split = cell(row, 'people');
    final heads = split.isEmpty ? 1.0 : double.tryParse(split);
    final status = cell(row, 'status').toLowerCase();
    final list = group('list', cell(row, 'list'), 'Personal');
    if (name.isEmpty) {
      skip('no name');
    } else if (price == null || price > maxAmount) {
      skip('no usable price');
    } else if (currency == null) {
      skip('unknown currency "${_short(column.isEmpty ? written : column)}"');
    } else if (beside == null) {
      skip('couldn\'t read the price "${_short(written)}"');
    } else if (charges.isNotEmpty && (percent == null || !percent.isFinite || percent < 0 || percent > maxTax)) {
      skip('bank charges "${_short(cell(row, 'tax'))}" isn\'t a percentage');
    } else if (billed == null) {
      skip("don't know how often \"${_short(cell(row, 'billed'))}\" is");
    } else if (dates.any((k) => date[k] == null && cell(row, k).isNotEmpty)) {
      skip("couldn't read its date");
    } else if (heads == null || heads != heads.roundToDouble() || heads < 1 || heads > maxPeople) {
      skip('it can be split between 1 to $maxPeople, not "${_short(split)}"');
    } else if (!const ['', 'active', 'paused', 'cancelled', 'canceled'].contains(status)) {
      skip('unknown status "${_short(status)}"');
    } else if (status.startsWith('cancel') && date['cancelledOn'] == null) {
      // Guessing the day would count money as spent that may not have been.
      skip('cancelled, with no "Cancelled on" date');
    } else if (cell(row, 'list').isEmpty ? hadName.contains(name.toLowerCase()) : had.contains(key(name, list))) {
      skip('you already have it');
    } else if (!met.add(key(name, list))) {
      skip('listed twice in the file');
    } else if (items.length >= maxImport) {
      skip('only $maxImport at a time');
    } else {
      final (cycle, every) = billed;
      final (next, started, counted) = (date['next'], date['started'], date['counted']);
      final pay = cell(row, 'pay').toLowerCase();
      final tax = at.containsKey('tax') ? percent ?? 0 : (currency == home ? 0.0 : bankTax);
      final note = cell(row, 'note');
      while (ids.contains('$stamp')) {
        stamp++;
      }
      ids.add('$stamp');
      Subscription made(DateTime first) => Subscription(
        id: '$stamp',
        name: name,
        icon: icon(name),
        amount: amount!,
        currency: currency,
        first: first,
        cycle: cycle,
        everyDays: every,
        people: heads.round(),
        tax: tax.clamp(0, maxTax).toDouble(),
        reminders: reminders,
        category: group('category', cell(row, 'category'), 'Entertainment'),
        list: list,
        payWith: payments.firstWhere((p) => p.toLowerCase() == pay, orElse: () => payWith),
        note: note.characters.take(_maxNote).toString(),
        checked: today,
      );

      // "Counted from" is the day the export's own schedule runs from. A next
      // payment that doesn't fall on it was typed over, and wins.
      var s = made(counted ?? started ?? next ?? today);
      if (next != null && s.chargesBetween(next, next).isEmpty) s = made(next);
      // One cancelled while paused had the pause first.
      final stopped = status.startsWith('cancel');
      if (status == 'paused' || (stopped && date['pausedOn'] != null)) s = s.setPaused(true, date['pausedOn'] ?? today);
      if (status.startsWith('cancel')) s = s.cancel(date['cancelledOn']!);
      for (final written in cell(row, 'skipped').split(';')) {
        final d = dayOf(written.trim(), monthFirst: monthFirst);
        if (d != null && d.year >= 2000 && d.year <= 2100) s = s.skip(d);
      }
      items.add(s);
    }
  }
  if (items.isEmpty && skipped.isEmpty) throw const FormatException('That file has headings but no subscriptions.');
  return (items: items, skipped: skipped, unread: unread);
}
